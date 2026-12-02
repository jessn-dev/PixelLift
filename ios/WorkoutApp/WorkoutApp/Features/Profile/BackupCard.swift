import SwiftUI

/// What the backup progress card shows (JBN-decision, 2026-12-01): turning on
/// "Back up this iPhone" or tapping "Back up now" shows progress, then the
/// result.
enum BackupCard: Equatable {
    case working(entries: Int)
    /// Every entry is backed up; `entries` were new in this run (0: nothing
    /// differed from the backup).
    case done(entries: Int, at: Date)
    case failed(BackupStatus)

    init(_ run: BackupController.Run) {
        switch run.status {
        case .backedUp(let at): self = .done(entries: run.entries, at: at)
        default: self = .failed(run.status)
        }
    }

    var title: String {
        switch self {
        case .working: "Backing up\u{2026}"
        case .done(let n, _): n == 0 ? "Already backed up" : "Backed up"
        case .failed: "Backup didn't finish"
        }
    }

    var detail: String {
        switch self {
        case .working(let n):
            n == 0 ? "Checking your backup." : (n == 1 ? "Saving 1 entry." : "Saving \(n) entries.")
        case .done(let n, let at):
            n == 0 ? "Nothing new since \(at.formatted(date: .omitted, time: .shortened))."
                   : (n == 1 ? "1 entry saved to your family backup." : "\(n) entries saved to your family backup.")
        case .failed(let status):
            "\(status.title). Your workouts are safe on this iPhone."
        }
    }
}

/// A centered card over a dimmed screen: a spinner while working, then a
/// check or a warning with the result.
struct BackupCardView: View {
    let card: BackupCard
    var close: () -> Void
    var retry: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.45).ignoresSafeArea()
                .onTapGesture { if !isWorking { close() } }
            VStack(spacing: 14) {
                icon.frame(height: 48)
                Text(card.title).font(.title3.bold()).foregroundStyle(Theme.textPrimary)
                Text(card.detail)
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
                switch card {
                case .working:
                    EmptyView()
                case .done:
                    Button("Done", action: close).buttonStyle(PrimaryButtonStyle())
                        .accessibilityIdentifier("backupCardDone")
                case .failed:
                    Button("Try again", action: retry).buttonStyle(PrimaryButtonStyle())
                    Button("Close", action: close).buttonStyle(SecondaryButtonStyle())
                }
            }
            .padding(24)
            .frame(maxWidth: 340)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.corner, style: .continuous).stroke(Theme.cardStroke))
            .padding(32)
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("backupCard")
        }
        .sensoryFeedback(trigger: card) { _, new in
            switch new {
            case .done: .success
            case .failed: .warning
            case .working: nil
            }
        }
    }

    private var isWorking: Bool {
        if case .working = card { return true }
        return false
    }

    @ViewBuilder private var icon: some View {
        switch card {
        case .working:
            ProgressView().controlSize(.large).tint(Theme.accent)
        case .done:
            Image(systemName: "checkmark.circle.fill").font(.system(size: 44)).foregroundStyle(Theme.green)
        case .failed:
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 40)).foregroundStyle(Theme.orange)
        }
    }
}

#Preview("Working") {
    BackupCardView(card: .working(entries: 12), close: {}, retry: {})
        .background(Theme.screenBackground)
        .preferredColorScheme(.dark)
}

#Preview("Backed up") {
    BackupCardView(card: .done(entries: 12, at: Date()), close: {}, retry: {})
        .background(Theme.screenBackground)
        .preferredColorScheme(.dark)
}

#Preview("Failed") {
    BackupCardView(card: .failed(.notOnFamilyList(code: "not_invited")), close: {}, retry: {})
        .background(Theme.screenBackground)
        .preferredColorScheme(.dark)
}
