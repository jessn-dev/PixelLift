import Foundation
import Observation
import os

/// The latest diary check result, shown in Settings (glance pass §8).
@Observable
final class DiaryCheckStatus {
    struct ErrorCode: Equatable {
        let domain: String
        let code: Int
    }

    enum State: Equatable {
        case idle
        case checking
        case consistent(setCount: Int, revision: Int, date: Date)
        case mismatch(missing: Int, extra: Int, revision: Int, date: Date)
        case failed(ErrorCode, date: Date)
    }

    private(set) var state = State.idle
    private(set) var reportURL: URL?
    private(set) var reportError: ErrorCode?
    private(set) var reportFiles: [URL] = DiaryCheck.reportFiles()
    /// Counts checks, so an older check finishing late can't overwrite a newer one.
    private var run = 0

    /// A result is current only while no write has happened since its snapshot.
    func isCurrent(storeRevision: Int) -> Bool {
        switch state {
        case .consistent(_, let revision, _), .mismatch(_, _, let revision, _): revision == storeRevision
        default: false
        }
    }

    var hasMismatch: Bool {
        if case .mismatch = state { return true }
        return false
    }

    func check(store: EventStore) async {
        run += 1
        let mine = run
        state = .checking
        reportURL = nil
        reportError = nil
        do {
            let result = try await DiaryCheck.run(store: store)
            guard mine == run else { return }
            switch result.outcome {
            case .consistent(let count):
                state = .consistent(setCount: count, revision: result.revision, date: Date())
                Log.session.notice("diary check match sets=\(count, privacy: .public) undecodable=\(result.undecodable, privacy: .public)")
            case .mismatch(let missing, let extra):
                state = .mismatch(missing: missing.count, extra: extra.count, revision: result.revision, date: Date())
                Log.session.error("""
                    diary check mismatch missing=\(missing.count, privacy: .public) extra=\(extra.count, privacy: .public) \
                    undecodable=\(result.undecodable, privacy: .public)
                    """)
                do {
                    reportURL = try DiaryCheck.writeReport(result.outcome)
                } catch {
                    let ns = error as NSError
                    reportError = ErrorCode(domain: ns.domain, code: ns.code)
                }
            }
        } catch {
            guard mine == run else { return }
            let ns = error as NSError
            state = .failed(ErrorCode(domain: ns.domain, code: ns.code), date: Date())
            Log.session.error("diary check failed error=\(ns.domain, privacy: .public) \(ns.code, privacy: .public)")
        }
        reportFiles = DiaryCheck.reportFiles()
    }
}
