# PixelLift privacy policy

Last updated December 2, 2026. The app shows the same text under Settings › About › Privacy (`PrivacyView.swift`); keep the two, and the privacy manifest (`PrivacyInfo.xcprivacy`), in step.

**On your iPhone.** Your workout diary (workouts, sets, weights, reps, notes, programs and your profile) is kept on your iPhone. PixelLift works fully without an account: logging, history and export never need a sign-in.

**No ads, no tracking.** PixelLift has no ads and no analytics, doesn't track you across apps or websites, and never sells or shares your data.

**Sign in with Apple.** When you sign in, PixelLift receives the ID Apple gives it for you, and your email (or a Hide My Email address) and name if you choose to share them. They're kept in Amazon Cognito (Amazon Web Services, Ohio, USA) to sign you in and keep your backup yours.

**Backup.** Backup is off until you turn on "Back up this iPhone". Then every diary entry is sent over HTTPS to Amazon DynamoDB (Ohio, USA), where AWS encrypts it. Only your account can read it back. The developer runs the AWS account that stores it; it isn't shared with anyone else. The server keeps a short log of each backup call (a scrambled account ID, how many entries, the result) for 7 days, never what you logged.

**Imports.** Spreadsheets, PDFs and photos you import are read on your iPhone; nothing is uploaded. A web link you import is fetched once, by your iPhone, from that website.

**Deleting your data.** Settings › Account › Delete account deletes your backup and your sign-in, and removes PixelLift from Sign in with Apple. Your workouts stay on your iPhone until you delete them or the app. "Export my data" gives you a copy at any time.

**Before the public beta release:** this page is published with GitHub Pages once the repository is public (JBN-decision 2026-12-02); that URL goes in App Store Connect. A contact address for privacy questions is still to be chosen.
