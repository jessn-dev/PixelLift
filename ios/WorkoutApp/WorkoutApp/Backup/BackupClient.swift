import Foundation

/// Where the backup Lambda lives.
///
/// **Placeholder.** There is no AWS account yet (decided 2026-11-24): the
/// Function URL and region are filled in after `terraform apply` prints
/// `backup_url`. While `current` is `nil`, backup stays off and makes no calls.
nonisolated struct BackupConfig: Sendable, Equatable {
    let endpoint: URL
    let region: String

    static let current: BackupConfig? = nil
}

/// Supplies signing credentials and the identity they belong to.
///
/// **Placeholder.** The real provider uses Cognito; the M6.1 identity spike
/// decides between package A (user pool + identity pool, silent refresh) and
/// package B (identity pool federating Apple directly). See the Epic 1b design,
/// "Identity and sign-in".
nonisolated protocol BackupCredentialsProvider: Sendable {
    /// The identity bound to the diary (D7): the Cognito identity id or the
    /// user-pool `sub`, whichever the spike picks.
    func identity() async throws -> String
    func credentials() async throws -> AWSCredentials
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

    let config: BackupConfig
    let credentials: any BackupCredentialsProvider
    let transport: any BackupTransport
    var now: @Sendable () -> Date = { Date() }

    private var signer: SigV4Signer { SigV4Signer(region: config.region, service: "lambda") }

    private func url(_ path: String, query: [URLQueryItem] = []) -> URL {
        var c = URLComponents(url: config.endpoint.appending(path: path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty { c.queryItems = query }
        return c.url!
    }

    private func call(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        var request = request
        request.timeoutInterval = 30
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

nonisolated struct BackupReplyError: Error, Equatable {
    let reply: BackupReply
}
