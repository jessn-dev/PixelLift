import Foundation
import Testing
@testable import WorkoutApp

/// A scripted Cognito: answers each `X-Amz-Target` from a table and records
/// the requests.
nonisolated final class FakeCognito: BackupTransport, @unchecked Sendable {
    private let lock = NSLock()
    var answers: [String: (Int, [String: Any])] = [:]
    private(set) var calls: [(target: String, body: [String: Any], url: URL)] = []

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        lock.withLock {
            let target = request.value(forHTTPHeaderField: "X-Amz-Target")?.components(separatedBy: ".").last ?? ""
            let body = (try? JSONSerialization.jsonObject(with: request.httpBody ?? Data())) as? [String: Any] ?? [:]
            calls.append((target, body, request.url!))
            let (status, json) = answers[target] ?? (400, ["__type": "NotScripted", "message": target])
            return (try! JSONSerialization.data(withJSONObject: json),
                    HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!)
        }
    }

    func targets() -> [String] { lock.withLock { calls.map(\.target) } }
    func body(_ target: String) -> [String: Any]? { lock.withLock { calls.last { $0.target == target }?.body } }
}

nonisolated final class MemoryTokenStore: TokenStore, @unchecked Sendable {
    private let lock = NSLock()
    private var tokens: CognitoTokens?
    init(_ t: CognitoTokens? = nil) { tokens = t }
    func load() -> CognitoTokens? { lock.withLock { tokens } }
    func save(_ t: CognitoTokens) throws { lock.withLock { tokens = t } }
    func clear() { lock.withLock { tokens = nil } }
}

struct CognitoAuthTests {
    let t0 = Date(timeIntervalSince1970: 1_790_000_000)

    private func client(_ fake: FakeCognito) -> CognitoAuthClient {
        let t0 = self.t0
        return CognitoAuthClient(config: .family, transport: fake, now: { t0 })
    }

    private func signedIn(_ fake: FakeCognito) {
        fake.answers["InitiateAuth"] = (200, ["ChallengeName": "CUSTOM_CHALLENGE", "Session": "sess-1"])
        fake.answers["RespondToAuthChallenge"] = (200, ["AuthenticationResult": [
            "IdToken": "id-1", "RefreshToken": "refresh-1", "ExpiresIn": 3600]])
    }

    @Test func signInWithAppleSignsUpThenAnswersTheChallenge() async throws {
        let fake = FakeCognito()
        fake.answers["SignUp"] = (200, ["UserConfirmed": true])
        signedIn(fake)
        let store = MemoryTokenStore()
        let session = CognitoSession(client: client(fake), store: store)
        try await session.signInWithApple(appleToken: "apple-jwt", appleUser: "001.abc.002",
                                          email: "x@privaterelay.appleid.com", rawNonce: "n0nce")

        #expect(fake.targets() == ["SignUp", "InitiateAuth", "RespondToAuthChallenge"])
        let signUp = try #require(fake.body("SignUp"))
        #expect(signUp["Username"] as? String == "001.abc.002")
        #expect(signUp["ClientId"] as? String == CognitoConfig.family.appClientId)
        #expect((signUp["ClientMetadata"] as? [String: String]) == ["apple_identity_token": "apple-jwt", "apple_nonce": "n0nce"])
        #expect((signUp["UserAttributes"] as? [[String: String]])?.first == ["Name": "email", "Value": "x@privaterelay.appleid.com"])
        let password = try #require(signUp["Password"] as? String)
        #expect(password.count >= 16)

        let start = try #require(fake.body("InitiateAuth"))
        #expect(start["AuthFlow"] as? String == "CUSTOM_AUTH")
        let answer = try #require(fake.body("RespondToAuthChallenge"))
        #expect((answer["ChallengeResponses"] as? [String: String]) == ["USERNAME": "001.abc.002", "ANSWER": "apple-jwt"])
        #expect((answer["ClientMetadata"] as? [String: String]) == ["apple_nonce": "n0nce"])
        #expect(answer["Session"] as? String == "sess-1")

        #expect(store.load()?.idToken == "id-1")
        #expect(store.load()?.refreshToken == "refresh-1")
        #expect(await session.isSignedIn)
        #expect(try await session.identity() == "001.abc.002")
        #expect(fake.calls.allSatisfy { $0.url.host() == "cognito-idp.us-east-2.amazonaws.com" })
    }

    /// The Apple name goes on the account (JBN-decision, 2026-12-01): in
    /// SignUp for a new user, and through UpdateUserAttributes for one made
    /// before the name was asked for. A failed refresh afterwards never
    /// blocks sign-in.
    @Test func theAppleNameIsSavedOnTheAccount() async throws {
        let fake = FakeCognito()
        fake.answers["SignUp"] = (400, ["__type": "com.amazonaws#UsernameExistsException", "message": "exists"])
        fake.answers["InitiateAuth"] = (200, ["ChallengeName": "CUSTOM_CHALLENGE", "Session": "sess-1"])
        fake.answers["RespondToAuthChallenge"] = (200, ["AuthenticationResult": [
            "IdToken": "id-1", "RefreshToken": "refresh-1", "AccessToken": "access-1", "ExpiresIn": 3600]])
        fake.answers["UpdateUserAttributes"] = (200, [:])
        let session = CognitoSession(client: client(fake), store: MemoryTokenStore())
        try await session.signInWithApple(appleToken: "t", appleUser: "u", email: nil, name: "Jesse Ngolab", rawNonce: "n")

        #expect((fake.body("SignUp")?["UserAttributes"] as? [[String: String]]) == [["Name": "name", "Value": "Jesse Ngolab"]])
        let update = try #require(fake.body("UpdateUserAttributes"))
        #expect(update["AccessToken"] as? String == "access-1")
        #expect((update["UserAttributes"] as? [[String: String]]) == [["Name": "name", "Value": "Jesse Ngolab"]])
        #expect(fake.targets() == ["SignUp", "InitiateAuth", "RespondToAuthChallenge", "UpdateUserAttributes", "InitiateAuth"])
        #expect(await session.isSignedIn)
    }

    @Test func aReturningUserIsNotAnError() async throws {
        let fake = FakeCognito()
        fake.answers["SignUp"] = (400, ["__type": "com.amazonaws#UsernameExistsException", "message": "exists"])
        signedIn(fake)
        let session = CognitoSession(client: client(fake), store: MemoryTokenStore())
        try await session.signInWithApple(appleToken: "t", appleUser: "u", email: nil, rawNonce: "n")
        #expect(await session.isSignedIn)
        #expect(fake.body("SignUp")?["UserAttributes"] == nil, "no email, no attribute")
    }

    @Test func aRefusedSignUpStopsAndStoresNothing() async throws {
        let fake = FakeCognito()
        fake.answers["SignUp"] = (400, ["__type": "UserLambdaValidationException",
                                        "message": "PreSignUp failed with error Apple sign-in could not be verified."])
        let store = MemoryTokenStore()
        let session = CognitoSession(client: client(fake), store: store)
        await #expect(throws: CognitoError.self) {
            try await session.signInWithApple(appleToken: "t", appleUser: "u", email: nil, rawNonce: "n")
        }
        #expect(store.load() == nil)
        #expect(fake.targets() == ["SignUp"])
    }

    private func stored(expiresIn seconds: TimeInterval) -> CognitoTokens {
        CognitoTokens(idToken: "old-id", refreshToken: "refresh-1", expiresAt: t0.addingTimeInterval(seconds), username: "u")
    }

    @Test func anExpiringIdTokenIsRefreshedAndTheRefreshTokenKept() async throws {
        let fake = FakeCognito()
        fake.answers["InitiateAuth"] = (200, ["AuthenticationResult": ["IdToken": "new-id", "ExpiresIn": 3600]])
        let store = MemoryTokenStore(stored(expiresIn: 60))
        let session = CognitoSession(client: client(fake), store: store)
        #expect(try await session.idToken() == "new-id")
        #expect(fake.body("InitiateAuth")?["AuthFlow"] as? String == "REFRESH_TOKEN_AUTH")
        #expect(store.load()?.refreshToken == "refresh-1")

        let fresh = CognitoSession(client: client(FakeCognito()), store: MemoryTokenStore(stored(expiresIn: 3000)))
        #expect(try await fresh.idToken() == "old-id", "no refresh while valid")
    }

    @Test func aDeadRefreshTokenSignsOut() async throws {
        let fake = FakeCognito()
        fake.answers["InitiateAuth"] = (400, ["__type": "NotAuthorizedException", "message": "Refresh Token has expired"])
        let store = MemoryTokenStore(stored(expiresIn: 0))
        let session = CognitoSession(client: client(fake), store: store)
        await #expect(throws: CognitoError.signedOut) { try await session.idToken() }
        #expect(store.load() == nil)
        await #expect(throws: BackupCredentialsError.signedOut) { try await session.credentials() }
    }

    @Test func credentialsComeFromTheIdentityPoolAndAreCached() async throws {
        let fake = FakeCognito()
        fake.answers["GetId"] = (200, ["IdentityId": "us-east-2:abc"])
        fake.answers["GetCredentialsForIdentity"] = (200, ["IdentityId": "us-east-2:abc", "Credentials": [
            "AccessKeyId": "ASIA", "SecretKey": "secret", "SessionToken": "tok",
            "Expiration": t0.addingTimeInterval(3600).timeIntervalSince1970]])
        let session = CognitoSession(client: client(fake), store: MemoryTokenStore(stored(expiresIn: 3000)))
        let c = try await session.credentials()
        #expect(c.accessKeyId == "ASIA" && c.sessionToken == "tok")
        let logins = fake.body("GetId")?["Logins"] as? [String: String]
        #expect(logins == [CognitoConfig.family.providerName: "old-id"])
        _ = try await session.credentials()
        #expect(fake.targets().filter { $0 == "GetCredentialsForIdentity" }.count == 1, "cached")
        #expect(fake.calls.contains { $0.url.host() == "cognito-identity.us-east-2.amazonaws.com" })
    }

    @Test func aMemberOutsideInvitedGetsNoCredentials() async throws {
        let fake = FakeCognito()
        fake.answers["GetId"] = (200, ["IdentityId": "us-east-2:abc"])
        fake.answers["GetCredentialsForIdentity"] = (400, ["__type": "NotAuthorizedException", "message": "denied this request"])
        let session = CognitoSession(client: client(fake), store: MemoryTokenStore(stored(expiresIn: 3000)))
        await #expect(throws: CognitoError.self) { try await session.credentials() }
    }

    @Test func backupCallsCarryTheIdToken() async throws {
        let server = FakeBackupServer()
        struct WithToken: BackupCredentialsProvider {
            func identity() async throws -> String { "u" }
            func credentials() async throws -> AWSCredentials {
                AWSCredentials(accessKeyId: "a", secretAccessKey: "b", sessionToken: "c", expiration: nil)
            }
            func currentIdToken() async throws -> String? { "id-token-xyz" }
        }
        let recorder = HeaderRecorder(inner: server)
        let client = BackupClient(config: BackupConfig(endpoint: URL(string: "https://x.lambda-url.us-east-2.on.aws/")!, region: "us-east-2"),
                                  credentials: WithToken(), transport: recorder)
        _ = try await client.head()
        #expect(recorder.last?.value(forHTTPHeaderField: "X-Pixellift-Id-Token") == "id-token-xyz")
        #expect(recorder.last?.value(forHTTPHeaderField: "Authorization")?.contains("x-pixellift-id-token") == true,
                "the token header is signed too")
    }
}

nonisolated final class HeaderRecorder: BackupTransport, @unchecked Sendable {
    let inner: any BackupTransport
    private let lock = NSLock()
    private var _last: URLRequest?
    var last: URLRequest? { lock.withLock { _last } }
    init(inner: any BackupTransport) { self.inner = inner }
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        lock.withLock { _last = request }
        return try await inner.send(request)
    }
}

struct AuthStateTests {
    private func jwt(_ claims: [String: Any]) -> String {
        let payload = try! JSONSerialization.data(withJSONObject: claims).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        return "eyJhbGciOiJSUzI1NiJ9.\(payload).sig"
    }

    @Test func readsTheEmailClaimForDisplay() {
        #expect(AuthState.email(fromIdToken: jwt(["email": "me@example.com", "sub": "x"])) == "me@example.com")
        #expect(AuthState.email(fromIdToken: jwt(["sub": "x"])) == nil)
        #expect(AuthState.email(fromIdToken: "not-a-jwt") == nil)
        #expect(AuthState.claim("name", fromIdToken: jwt(["name": "Jesse Ngolab"])) == "Jesse Ngolab")
        #expect(AuthState.claim("name", fromIdToken: jwt(["name": ""])) == nil)
    }

    @MainActor @Test func signedInStateComesFromTheTokenStore() {
        let t = CognitoTokens(idToken: jwt(["email": "a@privaterelay.appleid.com"]), refreshToken: "r",
                              expiresAt: Date(), username: "u")
        let state = AuthState(store: MemoryTokenStore(t))
        #expect(state.isSignedIn)
        #expect(ProfileView.displayEmail(state.email!) == "Hide My Email address")
        #expect(!AuthState(store: MemoryTokenStore()).isSignedIn)
    }
}
