import Foundation

/// The family user pool and identity pool (Terraform: `backend/infra/data`).
/// Public app-client values, not secrets: a public client has no secret.
nonisolated struct CognitoConfig: Sendable, Equatable {
    let region: String
    let userPoolId: String
    let appClientId: String
    let identityPoolId: String

    /// The `Logins` key for the identity pool.
    var providerName: String { "cognito-idp.\(region).amazonaws.com/\(userPoolId)" }

    static let family = CognitoConfig(region: "us-east-2", userPoolId: "us-east-2_8iFGtcyHJ",
                                      appClientId: "43me9ismqcfm0g44ueen1einqi",
                                      identityPoolId: "us-east-2:b4850cf0-ce69-4069-a657-93ff420fea7b")
}

/// User-pool tokens after a sign-in or refresh.
nonisolated struct CognitoTokens: Codable, Sendable, Equatable {
    var idToken: String
    var refreshToken: String
    /// When the ID token expires (Cognito: 60 minutes).
    var expiresAt: Date
    /// Apple's `sub`, which is the Cognito username.
    var username: String
    /// For calls on the user's own account (setting the name). Missing in
    /// tokens saved before 2026-12-01.
    var accessToken: String? = nil
}

nonisolated enum CognitoError: Error, Equatable, LocalizedError {
    /// A refusal from Cognito: `type` is its `__type` (e.g. `UsernameExistsException`).
    case service(type: String, message: String)
    case unexpectedResponse
    /// No stored session, or the refresh token no longer works: sign in again.
    case signedOut

    var errorDescription: String? {
        switch self {
        case .service(let type, let message): "\(message) (\(type))"
        case .unexpectedResponse: "The sign-in service sent an unexpected answer."
        case .signedOut: "Please sign in again."
        }
    }
}

/// The Cognito calls the app makes: user-pool sign-up and custom auth, and
/// identity-pool credentials. JSON over HTTPS, unsigned (public client), sent
/// through `BackupTransport` so tests can fake it.
nonisolated struct CognitoAuthClient: Sendable {
    let config: CognitoConfig
    let transport: any BackupTransport
    var now: @Sendable () -> Date = { Date() }

    private func call(_ service: String, _ target: String, _ body: [String: Any]) async throws -> [String: Any] {
        let host = service == "idp" ? "cognito-idp" : "cognito-identity"
        let prefix = service == "idp" ? "AWSCognitoIdentityProviderService" : "AWSCognitoIdentityService"
        var r = URLRequest(url: URL(string: "https://\(host).\(config.region).amazonaws.com/")!)
        r.httpMethod = "POST"
        r.timeoutInterval = 20
        r.setValue("application/x-amz-json-1.1", forHTTPHeaderField: "Content-Type")
        r.setValue("\(prefix).\(target)", forHTTPHeaderField: "X-Amz-Target")
        r.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await transport.send(r)
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] ?? [:]
        guard response.statusCode == 200 else {
            let type = (json["__type"] as? String ?? "Unknown").components(separatedBy: "#").last ?? "Unknown"
            throw CognitoError.service(type: type, message: json["message"] as? String ?? json["Message"] as? String ?? "")
        }
        return json
    }

    /// First sign-in with this Apple ID: create the user. The pre sign-up
    /// trigger verifies the token and confirms the user. A user who already
    /// exists is not an error here.
    func signUp(username: String, email: String?, name: String? = nil, appleToken: String, rawNonce: String) async throws {
        var body: [String: Any] = [
            "ClientId": config.appClientId,
            "Username": username,
            // Never used: sign-in is always the Apple challenge.
            "Password": Self.throwawayPassword(),
            "ClientMetadata": ["apple_identity_token": appleToken, "apple_nonce": rawNonce],
        ]
        var attributes: [[String: String]] = []
        if let email { attributes.append(["Name": "email", "Value": email]) }
        if let name { attributes.append(["Name": "name", "Value": name]) }
        if !attributes.isEmpty { body["UserAttributes"] = attributes }
        do {
            _ = try await call("idp", "SignUp", body)
        } catch CognitoError.service(let type, _) where type == "UsernameExistsException" {
            return
        }
    }

    /// Custom auth: one challenge, answered with the Apple token.
    func signIn(username: String, appleToken: String, rawNonce: String) async throws -> CognitoTokens {
        let start = try await call("idp", "InitiateAuth", [
            "ClientId": config.appClientId, "AuthFlow": "CUSTOM_AUTH",
            "AuthParameters": ["USERNAME": username],
        ])
        guard start["ChallengeName"] as? String == "CUSTOM_CHALLENGE", let session = start["Session"] as? String else {
            throw CognitoError.unexpectedResponse
        }
        let done = try await call("idp", "RespondToAuthChallenge", [
            "ClientId": config.appClientId, "ChallengeName": "CUSTOM_CHALLENGE", "Session": session,
            "ChallengeResponses": ["USERNAME": username, "ANSWER": appleToken],
            "ClientMetadata": ["apple_nonce": rawNonce],
        ])
        return try tokens(from: done, username: username, refreshToken: nil)
    }

    /// Saves the Apple name on the user's account, so the ID token carries
    /// it on every sign-in (Apple sends the name only once).
    func setName(_ name: String, accessToken: String) async throws {
        _ = try await call("idp", "UpdateUserAttributes", [
            "AccessToken": accessToken, "UserAttributes": [["Name": "name", "Value": name]],
        ])
    }

    /// Deletes the signed-in user from the user pool (account deletion,
    /// 2026-12-02). Cognito's own self-service call: the access token proves
    /// who is asking, so no backend is needed.
    func deleteUser(accessToken: String) async throws {
        _ = try await call("idp", "DeleteUser", ["AccessToken": accessToken])
    }

    /// A new ID token from the refresh token (Cognito keeps the refresh token).
    func refresh(_ current: CognitoTokens) async throws -> CognitoTokens {
        do {
            let r = try await call("idp", "InitiateAuth", [
                "ClientId": config.appClientId, "AuthFlow": "REFRESH_TOKEN_AUTH",
                "AuthParameters": ["REFRESH_TOKEN": current.refreshToken],
            ])
            return try tokens(from: r, username: current.username, refreshToken: current.refreshToken)
        } catch CognitoError.service(let type, _) where type == "NotAuthorizedException" {
            throw CognitoError.signedOut
        }
    }

    private func tokens(from r: [String: Any], username: String, refreshToken: String?) throws -> CognitoTokens {
        guard let result = r["AuthenticationResult"] as? [String: Any],
              let id = result["IdToken"] as? String,
              let refresh = (result["RefreshToken"] as? String) ?? refreshToken else {
            throw CognitoError.unexpectedResponse
        }
        let seconds = (result["ExpiresIn"] as? Int) ?? 3600
        return CognitoTokens(idToken: id, refreshToken: refresh, expiresAt: now().addingTimeInterval(TimeInterval(seconds)),
                             username: username, accessToken: result["AccessToken"] as? String)
    }

    /// Identity-pool credentials for an ID token. Only `invited` members get
    /// any (role mapping with Deny); others get NotAuthorizedException.
    func credentials(idToken: String) async throws -> AWSCredentials {
        let logins = [config.providerName: idToken]
        let id = try await call("identity", "GetId", ["IdentityPoolId": config.identityPoolId, "Logins": logins])
        guard let identityId = id["IdentityId"] as? String else { throw CognitoError.unexpectedResponse }
        let c = try await call("identity", "GetCredentialsForIdentity", ["IdentityId": identityId, "Logins": logins])
        guard let creds = c["Credentials"] as? [String: Any],
              let key = creds["AccessKeyId"] as? String, let secret = creds["SecretKey"] as? String,
              let token = creds["SessionToken"] as? String else {
            throw CognitoError.unexpectedResponse
        }
        let expiration = (creds["Expiration"] as? Double).map { Date(timeIntervalSince1970: $0) }
        return AWSCredentials(accessKeyId: key, secretAccessKey: secret, sessionToken: token, expiration: expiration)
    }

    /// Meets the pool's policy (16+ characters, upper, lower, digit). Random,
    /// never stored.
    static func throwawayPassword() -> String {
        var bytes = [UInt8](repeating: 0, count: 24)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return "Aa1" + bytes.map { String(format: "%02x", $0) }.joined()
    }
}
