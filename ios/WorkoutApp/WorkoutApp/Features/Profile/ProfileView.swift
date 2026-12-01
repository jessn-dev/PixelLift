import SwiftUI

/// The signed-in family member (tab shown only when signed in): the Apple
/// account, backup status, and Log out. Logging out keeps every entry on
/// this iPhone.
struct ProfileView: View {
    @Environment(AuthState.self) private var auth
    @Environment(BackupController.self) private var backup
    @Environment(EventStore.self) private var store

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
                        Text("Signed in with Apple")
                            .font(.headline)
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
                    set: { backup.setEnabled($0, store: store, signedIn: auth.isSignedIn) }))
                    .accessibilityIdentifier("backupToggle")
                if backup.isEnabledByUser {
                    LabeledContent("Status", value: backup.syncing ? "Backing up…" : backup.status.title)
                        .accessibilityIdentifier("backupStatus")
                    if let at = backup.lastBackupAt {
                        LabeledContent("Last backup", value: at.formatted(date: .abbreviated, time: .shortened))
                    }
                    Button("Back up now") { Task { await backup.syncNow() } }
                        .disabled(backup.syncing)
                        .accessibilityIdentifier("backUpNowButton")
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
    }

    /// A Hide My Email relay is long and random; say so instead of showing it.
    static func displayEmail(_ email: String) -> String {
        email.hasSuffix("@privaterelay.appleid.com") ? "Hide My Email address" : email
    }
}
