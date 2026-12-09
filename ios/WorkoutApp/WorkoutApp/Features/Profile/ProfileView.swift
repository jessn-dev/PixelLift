import SwiftUI

/// The signed-in family member (tab shown only when signed in): the Apple
/// account, backup status, and Log out. Logging out keeps every entry on
/// this iPhone.
struct ProfileView: View {
    @Environment(AuthState.self) private var auth
    @Environment(BackupController.self) private var backup
    @Environment(EventStore.self) private var store
    /// The progress card shown while turning backup on or "Back up now".
    @State private var card: BackupCard?
    /// "Take over?" for this account's backup (one active phone per account).
    @State private var takeOverAsk: ActiveElsewhere?
    @State private var takeOverNotice: String?
    /// Back up now or Take over has started but its card isn't up yet (it
    /// counts the entries first, or claims): the buttons stay disabled, so a
    /// second tap can't start another run.
    @State private var starting = false

    var body: some View {
        Form {
            Group {
            Section {
                HStack(spacing: 16) {
                    Image(systemName: "person.crop.circle.fill")
                        .font(.system(size: 52))
                        .foregroundStyle(Theme.accent)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(auth.name ?? "Signed in with Apple")
                            .font(.headline)
                            .accessibilityIdentifier("profileName")
                        Text(auth.email.map(Self.displayEmail) ?? "Email hidden")
                            .font(.subheadline)
                            .foregroundStyle(Theme.textSecondary)
                            .accessibilityIdentifier("profileEmail")
                    }
                }
                .padding(.vertical, 6)
            }

            Section {
                Toggle("Back up this iPhone", isOn: Binding(
                    get: { backup.isEnabledByUser },
                    set: { on in
                        // Back up now reports the run, so no second sync starts with it.
                        backup.setEnabled(on, store: store, signedIn: auth.isSignedIn, syncAtStart: !on)
                        if on { runBackup() }
                    }))
                    .accessibilityIdentifier("backupToggle")
                if backup.isEnabledByUser {
                    LabeledContent("Status", value: backup.syncing ? "Backing up…" : backup.status.title)
                        .accessibilityIdentifier("backupStatus")
                    if let at = backup.lastBackupAt {
                        LabeledContent("Last backup", value: at.formatted(date: .abbreviated, time: .shortened))
                    }
                    Button("Back up now") { runBackup() }
                        .disabled(backup.syncing || card != nil || starting)
                        .accessibilityIdentifier("backUpNowButton")
                    // One active phone per account (JBN-decision 2026-12-04):
                    // Cancel at sign-in offers Take over here later.
                    if case .notActiveDevice(let at) = backup.status {
                        Button("Take over backup on this iPhone") { takeOverAsk = ActiveElsewhere(lastBackupAt: at) }
                            .disabled(backup.syncing || card != nil || starting)
                            .accessibilityIdentifier("takeOverButton")
                    }
                }
            } header: {
                Text("Backup")
            } footer: {
                Text("Copies every entry to your family's private backup, so you can restore it on a new iPhone. Turn it on on the iPhone you train with: the first iPhone that backs up becomes this account's diary.")
            }

            Section {
                LogOutButton()
            } footer: {
                Text("Logging out keeps every entry on this iPhone.")
            }
                    }
            // Athletic Blue: rows on the theme's card surface.
            .listRowBackground(Theme.card)
        }
        .scrollContentBackground(.hidden)
        .background(Theme.screenBackground)
        .navigationTitle("Profile")
        .overlay {
            if let card {
                BackupCardView(card: card) { self.card = nil } retry: { runBackup() }
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: card)
        .alert("Signed in on another iPhone", isPresented: Binding(get: { takeOverAsk != nil },
                                                                 set: { if !$0 { takeOverAsk = nil } })) {
            Button("Take over") { takeOver() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(TakeOver.message(lastBackupAt: takeOverAsk?.lastBackupAt))
        }
        .alert("Couldn't take over", isPresented: Binding(get: { takeOverNotice != nil },
                                                       set: { if !$0 { takeOverNotice = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Backup on this iPhone stays off for now: \(takeOverNotice ?? ""). Try again later.")
        }
    }

    /// Shows "Backing up N entries…", runs the backup, then shows the result.
    private func runBackup() {
        starting = true
        Task {
            let entries = await backup.pendingEntries()
            starting = false
            card = .working(entries: entries)
            let run = await backup.backUpNow()
            card = BackupCard(run)
        }
    }

    /// Makes this iPhone the account's active device, then backs up.
    private func takeOver() {
        starting = true
        Task {
            let outcome = await backup.claim(takeOver: true)
            starting = false
            switch outcome {
            case .active: runBackup()
            case .otherPhone: takeOverNotice = "another iPhone took over first"
            case .failed(let why): takeOverNotice = why
            }
        }
    }

    /// A Hide My Email relay is long and random; say so instead of showing it.
    static func displayEmail(_ email: String) -> String {
        email.hasSuffix("@privaterelay.appleid.com") ? "Hide My Email address" : email
    }
}
