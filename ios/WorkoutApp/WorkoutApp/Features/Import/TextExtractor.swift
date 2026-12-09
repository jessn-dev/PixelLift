import Foundation
import PDFKit
import UIKit
import Vision

/// Pulls text out of PDFs, photos and web pages on the device, for the core's
/// `parse_text` (Universal Import phases 4-6; JBN-decision 2026-11-29:
/// the iPhone extracts, the core reads). Nothing leaves the phone except a
/// web page fetch the lifter asked for.
nonisolated enum TextExtractor {
    enum ExtractError: LocalizedError, Equatable {
        case noText
        case notAWebAddress
        case pageTooLarge
        case notAWebPage
        case httpStatus(Int)

        var errorDescription: String? {
            switch self {
            case .noText: "No text could be read from this file."
            case .notAWebAddress: "That isn't a web address. It should start with https://."
            case .pageTooLarge: "That page is too large to import (limit 2 MB)."
            case .notAWebPage: "That link isn't a web page. Try copying the program text and pasting it instead."
            case .httpStatus(let code): "The page couldn't be loaded (HTTP \(code)). Pages behind a login can't be imported; paste the text instead."
            }
        }
    }

    /// How a picked file is read.
    enum FileKind: Equatable { case spreadsheet, pdf, image }

    static func kind(ofFileNamed name: String) -> FileKind {
        switch (name as NSString).pathExtension.lowercased() {
        case "pdf": .pdf
        case "png", "jpg", "jpeg", "heic", "heif", "tif", "tiff", "gif", "bmp": .image
        default: .spreadsheet
        }
    }

    // MARK: PDF (phase 4)

    /// The PDF's text layer, page by page, or nil when it has none worth
    /// reading (a scan): then the pages go through text recognition.
    static func pdfText(_ data: Data) -> String? {
        guard let doc = PDFDocument(data: data) else { return nil }
        let pages = (0..<doc.pageCount).compactMap { doc.page(at: $0)?.string }
        let text = pages.joined(separator: "\n")
        return text.filter { !$0.isWhitespace }.count >= 20 ? text : nil
    }

    /// The PDF's text rebuilt from where each line sits on the page, so a
    /// table stored column by column reads row by row (`Goblet Squats   10-12
    /// 3-4`). The core keeps whichever reading finds more (2026-12-02).
    static func pdfLayoutText(_ data: Data) -> String {
        guard let doc = PDFDocument(data: data) else { return "" }
        let pages: [String] = (0..<doc.pageCount).compactMap { i in
            guard let page = doc.page(at: i),
                  let selection = page.selection(for: page.bounds(for: .mediaBox)) else { return nil }
            let pieces = selection.selectionsByLine().compactMap { line -> Piece? in
                guard let text = line.string?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
                return Piece(text: text, box: line.bounds(for: page))
            }
            return rows(from: pieces).joined(separator: "\n")
        }
        return pages.joined(separator: "\n")
    }

    /// The pages as images for text recognition (scanned PDFs, phase 5).
    static func pdfPageImages(_ data: Data, maxPages: Int = 20) -> [CGImage] {
        guard let doc = PDFDocument(data: data) else { return [] }
        return (0..<min(doc.pageCount, maxPages)).compactMap { i in
            guard let page = doc.page(at: i) else { return nil }
            let box = page.bounds(for: .mediaBox)
            let scale = 2000 / max(box.width, 1)
            return page.thumbnail(of: CGSize(width: box.width * scale, height: box.height * scale), for: .mediaBox).cgImage
        }
    }

    // MARK: Photos and scans (phase 5)

    /// One recognized piece of text: its string and normalized box (Vision's
    /// coordinates, origin at the bottom left).
    struct Piece: Equatable, Sendable {
        var text: String
        var box: CGRect
    }

    /// Recognizes the text in the images, on the device (Vision, offline).
    static func recognize(_ images: [CGImage]) async throws -> String {
        var pages: [String] = []
        for image in images {
            let pieces = try await Task.detached(priority: .userInitiated) { try pieces(in: image) }.value
            pages.append(rows(from: pieces).joined(separator: "\n"))
        }
        let text = pages.joined(separator: "\n")
        guard text.contains(where: { !$0.isWhitespace }) else { throw ExtractError.noText }
        return text
    }

    private static func pieces(in image: CGImage) throws -> [Piece] {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        // Exercise names and "3x12" aren't dictionary words.
        request.usesLanguageCorrection = false
        try VNImageRequestHandler(cgImage: image).perform([request])
        return (request.results ?? []).compactMap { obs in
            obs.topCandidates(1).first.map { Piece(text: $0.string, box: obs.boundingBox) }
        }
    }

    /// Puts recognized pieces back into lines, top to bottom: pieces whose
    /// vertical centers are within half a line of each other share a line,
    /// left to right, joined by a wide gap so the core splits them into
    /// columns (a name beside its sets and reps).
    static func rows(from pieces: [Piece]) -> [String] {
        let sorted = pieces.sorted { $0.box.midY > $1.box.midY }
        var lines: [[Piece]] = []
        for p in sorted {
            if let last = lines.last?.first, abs(last.box.midY - p.box.midY) < max(last.box.height, p.box.height) / 2 {
                lines[lines.count - 1].append(p)
            } else {
                lines.append([p])
            }
        }
        return lines.map { $0.sorted { $0.box.minX < $1.box.minX }.map(\.text).joined(separator: "   ") }
    }

    // MARK: Web pages (phase 6)

    /// Most bytes read from a page.
    static let maxPageBytes = 2_000_000

    /// Fetches a public page the lifter linked and returns its visible text.
    /// GET only, http or https, no cookies, 15 seconds, at most 2 MB, HTML or
    /// plain text. No JavaScript runs, so pages built by scripts or behind a
    /// login give little or nothing; pasting the text works for those.
    static func webText(_ url: URL, session: URLSession? = nil) async throws -> String {
        guard let scheme = url.scheme?.lowercased(), ["https", "http"].contains(scheme), url.host() != nil else {
            throw ExtractError.notAWebAddress
        }
        let session = session ?? {
            let config = URLSessionConfiguration.ephemeral
            config.timeoutIntervalForRequest = 15
            config.httpShouldSetCookies = false
            config.httpCookieAcceptPolicy = .never
            return URLSession(configuration: config)
        }()
        var request = URLRequest(url: url)
        request.setValue("text/html, text/plain", forHTTPHeaderField: "Accept")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw ExtractError.notAWebPage }
        guard (200..<300).contains(http.statusCode) else { throw ExtractError.httpStatus(http.statusCode) }
        guard data.count <= maxPageBytes else { throw ExtractError.pageTooLarge }
        let type = (http.value(forHTTPHeaderField: "Content-Type") ?? "").lowercased()
        let body = String(decoding: data, as: UTF8.self)
        if type.contains("text/plain") { return body }
        guard type.isEmpty || type.contains("html") else { throw ExtractError.notAWebPage }
        let text = htmlText(body)
        guard text.contains(where: { !$0.isWhitespace }) else { throw ExtractError.noText }
        return text
    }

    /// `&#8211;` and `&#x2013;` as characters.
    static func decodeNumericEntities(_ s: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: "&#(x[0-9a-fA-F]+|[0-9]+);") else { return s }
        var out = s
        for m in regex.matches(in: s, range: NSRange(s.startIndex..., in: s)).reversed() {
            guard let whole = Range(m.range, in: s), let code = Range(m.range(at: 1), in: s) else { continue }
            let digits = s[code]
            let value = digits.hasPrefix("x") ? UInt32(digits.dropFirst(), radix: 16) : UInt32(digits)
            let replacement = value.flatMap(Unicode.Scalar.init).map { String(Character($0)) } ?? ""
            out.replaceSubrange(whole, with: replacement)
        }
        return out
    }

    /// The visible text of an HTML page: scripts, styles and comments dropped;
    /// block ends become line breaks; table cells are separated by a wide gap
    /// so the core reads columns; common entities decoded.
    static func htmlText(_ html: String) -> String {
        var s = html
        for pattern in ["(?is)<!--.*?-->", "(?is)<script\\b.*?</script>", "(?is)<style\\b.*?</style>",
                        "(?is)<head\\b.*?</head>", "(?is)<noscript\\b.*?</noscript>"] {
            s = s.replacingOccurrences(of: pattern, with: " ", options: .regularExpression)
        }
        s = s.replacingOccurrences(of: "(?i)</t[dh]>", with: "   ", options: .regularExpression)
        s = s.replacingOccurrences(of: "(?i)<br\\s*/?>|</(p|div|li|tr|h[1-6]|section|article|ul|ol|table)>",
                                   with: "\n", options: .regularExpression)
        s = s.replacingOccurrences(of: "(?s)<[^>]+>", with: "", options: .regularExpression)
        // A fixed order, `&amp;` last: a dictionary's order changes between
        // runs, so `&amp;times;` came out as `×` or `&times;` at random. Last,
        // it decodes once: `&amp;times;` is the text `&times;`.
        let entities = [("&nbsp;", " "), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"),
                        ("&apos;", "'"), ("&ndash;", "–"), ("&mdash;", "—"), ("&times;", "×"), ("&hellip;", "…")]
        for (k, v) in entities { s = s.replacingOccurrences(of: k, with: v) }
        s = decodeNumericEntities(s)
        s = s.replacingOccurrences(of: "&amp;", with: "&")
        return s.components(separatedBy: "\n")
            .map { $0.replacingOccurrences(of: "[ \\t]{4,}", with: "   ", options: .regularExpression)
                .trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
    }
}
