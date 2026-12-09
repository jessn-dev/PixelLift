import Foundation
import Testing
import UIKit
import WorkoutCore
@testable import WorkoutApp

/// Universal Import phases 4-6: the iPhone extracts text, the core reads it.
struct TextExtractorTests {
    @Test func filesAreRoutedByExtension() {
        #expect(TextExtractor.kind(ofFileNamed: "plan.PDF") == .pdf)
        #expect(TextExtractor.kind(ofFileNamed: "board.heic") == .image)
        #expect(TextExtractor.kind(ofFileNamed: "plan.xlsx") == .spreadsheet)
        #expect(TextExtractor.kind(ofFileNamed: "plan.csv") == .spreadsheet)
    }

    @Test func htmlBecomesVisibleTextWithColumns() {
        let html = """
        <html><head><title>x</title><style>p{}</style></head><body>
        <script>var a = 1;</script><h2>Day 1 &ndash; Legs</h2>
        <table><tr><td>Back squat</td><td>3 &times; 5</td></tr><tr><td>Leg press</td><td>3x10</td></tr></table>
        <p>Rest&nbsp;90s &amp; stretch &#8211; done</p></body></html>
        """
        #expect(TextExtractor.htmlText(html).components(separatedBy: "\n") ==
                ["Day 1 – Legs", "Back squat   3 × 5", "Leg press   3x10", "Rest 90s & stretch – done"])
    }

    /// An escaped entity decodes once, the same way every run (a dictionary's
    /// order used to decide).
    @Test func escapedEntitiesDecodeOnce() {
        for _ in 0..<5 {
            #expect(TextExtractor.htmlText("<p>3 &amp;times; 5 &amp;#215;</p>") == "3 &times; 5 &#215;")
        }
    }

    @Test func recognizedPiecesGoBackIntoLines() {
        let p = { (t: String, x: Double, y: Double) in
            TextExtractor.Piece(text: t, box: CGRect(x: x, y: y, width: 0.2, height: 0.04))
        }
        let lines = TextExtractor.rows(from: [p("3x5", 0.6, 0.795), p("Day 1", 0.1, 0.9), p("Squat", 0.1, 0.8)])
        #expect(lines == ["Day 1", "Squat   3x5"])
    }

    @Test func aTextPDFReadsItsTextLayer() throws {
        let data = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 612, height: 792)).pdfData { ctx in
            ctx.beginPage()
            ("Day 1\nBack squat – 3 × 5\nBench press – 3 × 8" as NSString)
                .draw(at: CGPoint(x: 72, y: 72), withAttributes: [.font: UIFont.systemFont(ofSize: 18)])
        }
        let text = try #require(TextExtractor.pdfText(data))
        #expect(text.contains("Back squat"))
        #expect(TextExtractor.pdfText(Data("not a pdf".utf8)) == nil)
    }

    @Test func aPhotoIsReadOnTheDevice() async throws {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 1200, height: 400)).image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 1200, height: 400))
            ("Back squat     3x5" as NSString).draw(at: CGPoint(x: 60, y: 150),
                                                     withAttributes: [.font: UIFont.boldSystemFont(ofSize: 72)])
        }
        let text = try await TextExtractor.recognize([try #require(image.cgImage)])
        #expect(text.localizedCaseInsensitiveContains("squat"))
    }

    @Test func onlyWebAddressesAreFetched() async {
        await #expect(throws: TextExtractor.ExtractError.notAWebAddress) {
            _ = try await TextExtractor.webText(URL(string: "ftp://example.com/plan")!)
        }
        await #expect(throws: TextExtractor.ExtractError.notAWebAddress) {
            _ = try await TextExtractor.webText(URL(string: "file:///etc/hosts")!)
        }
    }

    @Test func pastedTextImportsThroughTheCore() async throws {
        let text = "Monday\nBack squat – 3 × 5\nBench press: 3x8 @ RPE 8\n"
        let draft = try await CoreBridge.parseText(text, sourceBytes: Data(text.utf8), fileName: "Pasted text.txt",
                                                   source: .text)
        #expect(draft.fileKind == "text")
        #expect(draft.rows.filter { $0.kind == .exercise }.map(\.exerciseText) == ["Back squat", "Bench press"])
    }
}
