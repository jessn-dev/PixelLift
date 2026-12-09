import CryptoKit
import Foundation

/// Temporary AWS credentials for signing. In Epic 1b they come from Cognito
/// (design D1-D3); the provider is chosen by the M6.1 identity spike.
nonisolated struct AWSCredentials: Sendable, Equatable {
    let accessKeyId: String
    let secretAccessKey: String
    let sessionToken: String?
    let expiration: Date?
}

/// AWS Signature Version 4 with CryptoKit (Epic 1b design D12). No AWS SDK.
///
/// Signs `host`, `x-amz-date`, `x-amz-security-token` and every header passed
/// in. The body's SHA-256 goes into the canonical request; no
/// `x-amz-content-sha256` header is sent (Lambda Function URLs don't need it).
/// Tested against vectors produced by botocore.
nonisolated struct SigV4Signer: Sendable {
    let region: String
    let service: String

    /// Returns `request` with `X-Amz-Date`, `X-Amz-Security-Token` and
    /// `Authorization` set. The clock must be within about 5 minutes of AWS,
    /// or the call fails with 403.
    func sign(_ request: URLRequest, credentials: AWSCredentials, now: Date = Date()) -> URLRequest {
        var request = request
        guard let url = request.url, let host = url.host() else { return request }
        let amzDate = Self.amzDateFormatter.string(from: now)
        let day = String(amzDate.prefix(8))

        request.setValue(amzDate, forHTTPHeaderField: "X-Amz-Date")
        if let token = credentials.sessionToken {
            request.setValue(token, forHTTPHeaderField: "X-Amz-Security-Token")
        }

        var headers: [String: String] = [:]
        for (k, v) in request.allHTTPHeaderFields ?? [:] where k.lowercased() != "authorization" {
            headers[k.lowercased()] = v.trimmingCharacters(in: .whitespaces)
        }
        let port = url.port.map { ":\($0)" } ?? ""
        headers["host"] = host + port
        let signedNames = headers.keys.sorted()
        let canonicalHeaders = signedNames.map { "\($0):\(headers[$0]!)\n" }.joined()
        let signedHeaders = signedNames.joined(separator: ";")

        let path = url.path(percentEncoded: true)
        let canonicalRequest = [
            request.httpMethod ?? "GET",
            path.isEmpty ? "/" : path,
            Self.canonicalQuery(url),
            canonicalHeaders,
            signedHeaders,
            Self.hex(SHA256.hash(data: request.httpBody ?? Data())),
        ].joined(separator: "\n")

        let scope = "\(day)/\(region)/\(service)/aws4_request"
        let stringToSign = [
            "AWS4-HMAC-SHA256",
            amzDate,
            scope,
            Self.hex(SHA256.hash(data: Data(canonicalRequest.utf8))),
        ].joined(separator: "\n")

        var key = SymmetricKey(data: Data("AWS4\(credentials.secretAccessKey)".utf8))
        for part in [day, region, service, "aws4_request"] {
            key = SymmetricKey(data: Data(HMAC<SHA256>.authenticationCode(for: Data(part.utf8), using: key)))
        }
        let signature = Self.hex(HMAC<SHA256>.authenticationCode(for: Data(stringToSign.utf8), using: key))

        request.setValue(
            "AWS4-HMAC-SHA256 Credential=\(credentials.accessKeyId)/\(scope), SignedHeaders=\(signedHeaders), Signature=\(signature)",
            forHTTPHeaderField: "Authorization")
        return request
    }

    /// Query pairs encoded per RFC 3986 and sorted by name, then value.
    static func canonicalQuery(_ url: URL) -> String {
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        let pairs: [(name: String, value: String)] = items.map { (encode($0.name), encode($0.value ?? "")) }
        let sorted = pairs.sorted { a, b in a.name == b.name ? a.value < b.value : a.name < b.name }
        return sorted.map { "\($0.name)=\($0.value)" }.joined(separator: "&")
    }

    private static let unreserved = CharacterSet(charactersIn:
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")

    static func encode(_ s: String) -> String {
        s.addingPercentEncoding(withAllowedCharacters: unreserved) ?? s
    }

    private static func hex<D: Sequence>(_ digest: D) -> String where D.Element == UInt8 {
        digest.map { String(format: "%02x", $0) }.joined()
    }

    private static let amzDateFormatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        // The POSIX locale already gives the Gregorian calendar; stated so the
        // year never follows a Buddhist or Japanese calendar.
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = TimeZone(identifier: "UTC")
        f.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        return f
    }()
}
