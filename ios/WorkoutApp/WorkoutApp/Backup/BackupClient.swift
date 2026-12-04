import Foundation

/// Where the backup Lambda lives: the code stack's `backup_url` output
/// (`backend/infra/code`), in the home region `us-east-2`. The Function URL
/// takes only SigV4-signed calls from invited family members (AWS_IAM plus
/// the Cognito ID token), so it isn't a secret. Set 2026-11-29 (M6.4).
/// Backup still runs only when the user turns on "Back up this iPhone".
nonisolated struct BackupConfig: Sendable, Equatable {
    let endpoint: URL
    let region: String

    static let current: BackupConfig? = BackupConfig(
        endpoint: URL(string: "https://ep5tjjso7z7hdettm3fnvsqydi0dyhdh.lambda-url.us-east-2.on.aws/")!,
        region: "us-east-2")
}

/// Supplies signing credentials and the identity they belong to.
///
/// In the app this is `CognitoSession` (package A, decided by the M6.1 spike):
/// Sign in with Apple through the family user pool, credentials from the
/// identity pool.
nonisolated protocol BackupCredentialsProvider: Sendable {
    /// The identity bound to the diary (D7): the Cognito identity id or the
    /// user-pool `sub`, whichever the spike picks.
    func identity() async throws -> String
    func credentials() async throws -> AWSCredentials
    /// The user-pool ID token sent as `X-Pixellift-Id-Token` (M6.1 spike:
    /// the Lambda can't tell members apart from IAM alone).
    func currentIdToken() async throws -> String?
}

extension BackupCredentialsProvider {
    func currentIdToken() async throws -> String? { nil }
}

nonisolated enum BackupCredentialsError: Error, Equatable {
    /// Not signed in, or the refresh failed: "Sign in again".
    case signedOut
}

/// Sends one HTTP request. `URLSession` in the app, a fake in tests.
nonisolated protocol BackupTransport: Sendable {
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

nonisolated struct URLSessionTransport: BackupTransport {
    let session: URLSession

    init(session: URLSession = .shared) { self.session = session }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return (data, http)
    }
}

/// The three backup routes, signed with SigV4 (Epic 1b design, "Backend API").
nonisolated struct BackupClient: Sendable {
    static let batchIdHeader = "X-Pixellift-Batch-Id"
    static let idTokenHeader = "X-Pixellift-Id-Token"
    /// One active phone per account (2026-12-04): this iPhone's `DeviceID`.
    static let deviceHeader = "X-Pixellift-Device"

    let config: BackupConfig
    let credentials: any BackupCredentialsProvider
    let transport: any BackupTransport
    var now: @Sendable () -> Date = { Date() }
    /// Sent as `X-Pixellift-Device` on every call; nil sends none.
    var deviceId: String? = DeviceID.current

    private var signer: SigV4Signer { SigV4Signer(region: config.region, service: "lambda") }

    private func url(_ path: String, query: [URLQueryItem] = []) -> URL {
        var c = URLComponents(url: config.endpoint.appending(path: path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty { c.queryItems = query }
        return c.url!
    }

    /// Signs and sends one request with the ID token header.
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        try await call(request)
    }

    private func call(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        var request = request
        request.timeoutInterval = 30
        if let token = try await credentials.currentIdToken() {
            request.setValue(token, forHTTPHeaderField: Self.idTokenHeader)
        }
        if let deviceId {
            request.setValue(deviceId, forHTTPHeaderField: Self.deviceHeader)
        }
        let signed = signer.sign(request, credentials: try await credentials.credentials(), now: now())
        return try await transport.send(signed)
    }

    /// `POST /v1/events` with one batch.
    func upload(_ batch: BackupBatch) async throws -> BackupReply {
        var r = URLRequest(url: url("v1/events"))
        r.httpMethod = "POST"
        r.httpBody = batch.body
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.setValue("seq-\(batch.firstSeq)-\(batch.lastSeq)", forHTTPHeaderField: Self.batchIdHeader)
        let (data, response) = try await call(r)
        return BackupReply.from(status: response.statusCode, body: data)
    }

    /// `GET /v1/head`. Returns the reply for any non-200 status.
    func head() async throws -> Result<BackupHead, BackupReplyError> {
        var r = URLRequest(url: url("v1/head"))
        r.httpMethod = "GET"
        let (data, response) = try await call(r)
        guard response.statusCode == 200 else {
            return .failure(BackupReplyError(reply: BackupReply.from(status: response.statusCode, body: data)))
        }
        return .success(try DiaryJSON.decoder().decode(BackupHead.self, from: data))
    }

    /// `GET /v1/events?after=<token>`: one restore page.
    func page(after token: String?) async throws -> Result<BackupPage, BackupReplyError> {
        var r = URLRequest(url: url("v1/events", query: token.map { [URLQueryItem(name: "after", value: $0)] } ?? []))
        r.httpMethod = "GET"
        let (data, response) = try await call(r)
        guard response.statusCode == 200 else {
            return .failure(BackupReplyError(reply: BackupReply.from(status: response.statusCode, body: data)))
        }
        return .success(try BackupPage.decode(data))
    }
}

/// The reply to `DELETE /v1/account`.
nonisolated struct AccountDeleteReply: Decodable, Equatable, Sendable {
    let deleted: Int
    /// More events are left: call again.
    let more: Bool
    /// Whether Apple's grant was revoked; nil when no code was sent.
    let appleRevoked: Bool?

    enum CodingKeys: String, CodingKey {
        case deleted, more
        case appleRevoked = "apple_revoked"
    }
}

extension BackupClient {
    /// `DELETE /v1/account`: deletes up to 500 backed-up events (the head
    /// first) and, with Apple's authorization code, revokes Apple's grant.
    /// Returns the reply for any non-200 status.
    func deleteAccount(appleAuthorizationCode: String?) async throws -> Result<AccountDeleteReply, BackupReplyError> {
        var r = URLRequest(url: config.endpoint.appending(path: "v1/account"))
        r.httpMethod = "DELETE"
        if let appleAuthorizationCode {
            r.httpBody = try JSONSerialization.data(withJSONObject: ["apple_authorization_code": appleAuthorizationCode])
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let (data, response) = try await send(r)
        guard response.statusCode == 200 else {
            return .failure(BackupReplyError(reply: BackupReply.from(status: response.statusCode, body: data)))
        }
        return .success(try JSONDecoder().decode(AccountDeleteReply.self, from: data))
    }
}

nonisolated struct BackupReplyError: Error, Equatable {
    let reply: BackupReply
}

/// The reply to `POST /v1/device/claim` when this iPhone is (now) active.
nonisolated struct DeviceClaimReply: Decodable, Equatable, Sendable {
    let active: Bool
}

extension BackupClient {
    /// `POST /v1/device/claim`: makes this iPhone the account's active
    /// device. Without `takeOver`, another active iPhone gets 409
    /// `device_not_active` (`BackupReply.deviceNotActive`); with it, this
    /// iPhone replaces that one. Returns the reply for any non-200 status.
    func claim(takeOver: Bool) async throws -> Result<DeviceClaimReply, BackupReplyError> {
        var r = URLRequest(url: config.endpoint.appending(path: "v1/device/claim"))
        r.httpMethod = "POST"
        r.httpBody = try JSONSerialization.data(withJSONObject: ["take_over": takeOver])
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let (data, response) = try await send(r)
        guard response.statusCode == 200 else {
            return .failure(BackupReplyError(reply: BackupReply.from(status: response.statusCode, body: data)))
        }
        return .success(try JSONDecoder().decode(DeviceClaimReply.self, from: data))
    }
}
