import Foundation
import os
import Security

/// Where the user-pool tokens live between launches.
nonisolated protocol TokenStore: Sendable {
    func load() -> CognitoTokens?
    func save(_ tokens: CognitoTokens) throws
    func clear()
}

/// The Keychain: this device only, readable after first unlock (so a
/// background sync can refresh).
nonisolated struct KeychainTokenStore: TokenStore {
    var service = "io.github.jessn-dev.WorkoutApp.cognito"
    var account = "family"

    private var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service, kSecAttrAccount as String: account]
    }

    func load() -> CognitoTokens? {
        var q = query
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return nil }
        return try? JSONDecoder().decode(CognitoTokens.self, from: data)
    }

    func save(_ tokens: CognitoTokens) throws {
        let data = try JSONEncoder().encode(tokens)
        let attrs: [String: Any] = [kSecValueData as String: data,
                                    kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        var status = SecItemUpdate(query as CFDictionary, attrs as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(query.merging(attrs) { $1 } as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw CognitoError.service(type: "Keychain", message: "status \(status)") }
    }

    func clear() { SecItemDelete(query as CFDictionary) }
}

/// The signed-in family member: Sign in with Apple through Cognito, token
/// refresh, and the backup credentials (`BackupCredentialsProvider`).
actor CognitoSession: BackupCredentialsProvider {
    private let client: CognitoAuthClient
    private let store: any TokenStore
    private var tokens: CognitoTokens?
    private var cached: AWSCredentials?
    /// Bumped on every sign-in and sign-out. A refresh or credentials call
    /// that awaited across one (actor reentrancy) sees a different value and
    /// drops its result, so a signed-out user's tokens never come back.
    private var generation = 0

    init(client: CognitoAuthClient, store: any TokenStore) {
        self.client = client
        self.store = store
        self.tokens = store.load()
    }

    var isSignedIn: Bool { tokens != nil }

    /// After the native Apple sheet: create the user if new, then sign in.
    func signInWithApple(appleToken: String, appleUser: String, email: String?, name: String? = nil,
                         rawNonce: String) async throws {
        try await client.signUp(username: appleUser, email: email, name: name, appleToken: appleToken, rawNonce: rawNonce)
        var t = try await client.signIn(username: appleUser, appleToken: appleToken, rawNonce: rawNonce)
        // An account made before the name was asked for gets it now, and a
        // fresh ID token carries it. A failure here never blocks sign-in.
        if let name, let access = t.accessToken {
            do {
                try await client.setName(name, accessToken: access)
                t = try await client.refresh(t)
            } catch {
                Log.backup.error("saving the Apple name failed")
            }
        }
        try store.save(t)
        tokens = t
        cached = nil
        generation += 1
        Log.backup.info("signed in with Apple")
    }

    func signOut() {
        store.clear()
        tokens = nil
        cached = nil
        generation += 1
    }

    /// Deletes this user from the user pool with a freshly refreshed access
    /// token, then signs out (account deletion, 2026-12-02). An access token
    /// is good for an hour and older saved tokens have none, so it always
    /// refreshes first.
    func deleteUser() async throws {
        guard let t = tokens else { throw CognitoError.signedOut }
        let fresh = try await client.refresh(t)
        guard let access = fresh.accessToken else { throw CognitoError.unexpectedResponse }
        try await client.deleteUser(accessToken: access)
        signOut()
    }

    /// A valid ID token, refreshed when it has less than 5 minutes left.
    func idToken() async throws -> String {
        guard var t = tokens else { throw CognitoError.signedOut }
        if t.expiresAt.timeIntervalSince(client.now()) < 300 {
            let started = generation
            do {
                t = try await client.refresh(t)
            } catch CognitoError.signedOut {
                if generation == started { signOut() }
                throw CognitoError.signedOut
            }
            // Signed out (or in as someone else) during the refresh.
            guard generation == started else { throw CognitoError.signedOut }
            try? store.save(t)
            tokens = t
            cached = nil
        }
        return t.idToken
    }

    // MARK: BackupCredentialsProvider

    func identity() async throws -> String {
        guard let t = tokens else { throw BackupCredentialsError.signedOut }
        return t.username
    }

    func credentials() async throws -> AWSCredentials {
        if let c = cached, let exp = c.expiration, exp.timeIntervalSince(client.now()) > 300 { return c }
        let started = generation
        let token: String
        do {
            token = try await idToken()
        } catch CognitoError.signedOut {
            throw BackupCredentialsError.signedOut
        }
        // Other errors (offline, a Cognito error) pass through, so the engine
        // waits for the network instead of asking to sign in again.
        let c = try await client.credentials(idToken: token)
        guard generation == started else { throw BackupCredentialsError.signedOut }
        cached = c
        return c
    }

    func currentIdToken() async throws -> String? { try await idToken() }
}
