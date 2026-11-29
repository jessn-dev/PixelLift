import SwiftUI

/// The signed-in family member (tab shown only when signed in): the Apple
/// account, backup status, and Log out. Logging out keeps every entry on
/// this iPhone.
struct ProfileView: View {
    @Environment(AuthState.self) private var auth

    var body: some View {
        Form {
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

            Section("Backup") {
                LabeledContent("Status", value: BackupStatus.off.title)
                Text("Backup to the cloud comes in a later beta build. Everything you log stays on this iPhone.")
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
            }

            Section {
                LogOutButton()
            } footer: {
                Text("Logging out keeps every entry on this iPhone.")
            }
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
