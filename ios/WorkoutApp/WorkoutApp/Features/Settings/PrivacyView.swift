import SwiftUI

/// Settings › About › Privacy (2026-12-02): what PixelLift keeps, where, and
/// how to delete it. Keep it in step with `PrivacyInfo.xcprivacy` and
/// `docs/privacy-policy.md`.
struct PrivacyView: View {
    static let updated = "December 2, 2026"

    var body: some View {
        List {
            section("On your iPhone",
                    "Your workout diary (workouts, sets, weights, reps, notes, programs and your profile) is kept on this iPhone. "
                        + "PixelLift works fully without an account: logging, history and export never need a sign-in.")
            section("No ads, no tracking",
                    "PixelLift has no ads and no analytics, doesn't track you across apps or websites, and never sells or shares your data.")
            section("Sign in with Apple",
                    "When you sign in, PixelLift receives the ID Apple gives it for you, and your email (or a Hide My Email address) "
                        + "and name if you choose to share them. They're kept in Amazon Cognito (Amazon Web Services, Ohio, USA) "
                        + "to sign you in and keep your backup yours.")
            section("Backup",
                    "Backup is off until you turn on \u{201C}Back up this iPhone\u{201D}. Then every diary entry is sent over HTTPS to "
                        + "Amazon DynamoDB (Ohio, USA), where AWS encrypts it. Only your account can read it back. The developer runs "
                        + "the AWS account that stores it; it isn't shared with anyone else. The server keeps a short log of each "
                        + "backup call (a scrambled account ID, how many entries, the result) for 7 days, never what you logged.")
            section("Imports",
                    "Spreadsheets, PDFs and photos you import are read on this iPhone; nothing is uploaded. A web link you import "
                        + "is fetched once, by this iPhone, from that website.")
            section("Deleting your data",
                    "Settings \u{203A} Account \u{203A} Delete account deletes your backup and your sign-in, and removes PixelLift from "
                        + "Sign in with Apple. Your workouts stay on this iPhone until you delete them or the app. "
                        + "\u{201C}Export my data\u{201D} gives you a copy at any time.")
            Section {
                Text("Last updated \(Self.updated)").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Privacy")
    }

    private func section(_ title: String, _ text: String) -> some View {
        Section(title) {
            Text(text).font(.callout)
        }
    }
}
