# Public beta (external TestFlight)

The steps between the family TestFlight builds and the first build that goes to Beta App Review for external testers. Written 2026-12-06 on JBN's request ("we need to finish up so we can have beta in a week"). Store assets (screenshots, icon variants, listing text) come later and aren't here.

Each item says who does it and its status. Status words follow the project rule: **Open** is a question only JBN can decide, **To do** is work not started, **Done** is checked.

## 1. Open decisions (JBN)

| # | Question | Why it matters | Status |
| :--- | :--- | :--- | :--- |
| O1 | Send a build to external testers before the M7 gate passes? | The 2-week gate runs from build 16 and can pass on 2026-12-19; the full M7 check (a month at $0, production drill) is set for 2027-01-01 (`docs/designs/epic1b_aws_backup.md`, milestone 6). A beta around 2026-12-13 is earlier than both. | Open |
| O2 | How do external testers get backup? | Only accounts in the Cognito `invited` group can back up; anyone else gets `403 not_invited` and uses the app offline. Choices: add each tester by hand (`family-testers.md`), or open registration (needs its own short design: kill-switch limits, cost). | Open |
| O3 | Contact address for privacy questions | `docs/privacy-policy.md` says it's still to be chosen. App Store Connect also asks for a feedback email. | Open |

## 2. Before the build goes to Beta App Review

| # | Step | Who | Runbook | Status |
| :--- | :--- | :--- | :--- | :--- |
| 1 | Create the Sign in with Apple key in the Apple Developer portal; store it in SSM | JBN (browser) | [account-deletion.md](./account-deletion.md), steps 1 to 2 | To do |
| 2 | Set `apple_key_id` in `backend/infra/code/terraform.tfvars` and deploy, so Delete account also revokes the Apple grant | Claude, after JBN's OK (a deploy is outward-facing) | account-deletion.md step 3, [deploy.md](./deploy.md) | To do (needs 1) |
| 3 | Delete a throwaway account end to end | JBN (iPhone) | account-deletion.md step 4 | To do (needs 2) |
| 4 | Fill in the contact address (O3); fix the path in the policy (the app shows More › Account › Delete account, the policy says Settings); update `PrivacyView.swift` to the same text | Claude | `docs/privacy-policy.md`, `account-deletion.md` line 3 | To do (needs O3) |
| 5 | Publish the privacy policy with GitHub Pages and note its URL | Claude, after JBN's OK (it publishes a page) | this file | To do (needs 4) |
| 6 | Run the rollback drill | Claude, after JBN's OK (redeploys code, never the table) | [drill.md](./drill.md), "Rollback drill" | To do |
| 7 | Test Take over on two iPhones | JBN (two iPhones) | [one-active-phone-test.md](./one-active-phone-test.md) | To do |
| 8 | App Store Connect › TestFlight: Test Information (beta description, feedback email, privacy policy URL from step 5) and the review notes below | JBN (browser) | this file | To do (needs 5) |
| 9 | Create an external testing group; add the build; submit for Beta App Review | JBN (browser) | this file | To do (needs O1 to 8) |

Already in place: `ITSAppUsesNonExemptEncryption` in `Info.plist`; in-app Delete account (route live since 2026-12-05T01:10Z); the app works fully without signing in (every UI test runs signed out with `-skip-sign-in`); `PrivacyInfo.xcprivacy`.

## 3. Notes for Beta App Review (draft)

Paste into App Store Connect › TestFlight › Test Information › Review notes. Edit to match O2.

> PixelLift is a workout log. No account is needed: on the first screen, tap "Continue offline" to use every feature (logging, history, programs, import, export).
>
> Sign in with Apple is optional and only turns on backup of the workout diary to the developer's AWS account. Backup is limited to invited testers during the beta; other accounts can sign in but backup answers "not invited", and the app keeps working offline.
>
> To delete an account: More › Account › Delete account. It deletes the backup and the sign-in and revokes Sign in with Apple.
>
> Suggested test: Continue offline › Programs › New program › Start from a template › pick one › Save › Home › Start › log a few sets › Finish.

## 4. After the beta, before the App Store release

From the design's follow-up order, item 4: decide on public registration and the allowlist (O2 may settle it), test the account lifecycle and backup deletion, run a full backup, restore and rollback exercise. Then the store listing, age rating, privacy labels and assets.
