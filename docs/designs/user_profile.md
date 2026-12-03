# PixelLift User Profile (proposal)

* **Author:** Jesse Ngolab
* **Date:** 2026-12-02
* **Status:** **[Proposed]**. Nothing here is decided. The author asked for a UserProfile with a username, an avatar and public RPG information. Every choice below is waiting for a JBN-decision.
* **Gates:** any code is **Blocked: G-M7** (2027-01-01), because it touches the backend and Settings. The RPG fields need Epic 2's scorer (E2.1) and R2 (class and tiers) first. Anything other users can see is **Blocked: public beta** (account deletion, privacy policy and Apple review, deferred by JBN-decision on 2026-12-02).
* **Sources:** the brief [pixellift_rpg_concepts.md](pixellift_rpg_concepts.md) (share card, G5, non-goals), [Amendment 1](pixellift_rpg_amendment_1.md) (Character tab, Legacy, derived state), [epic1b_aws_backup.md](epic1b_aws_backup.md) (Cognito, DynamoDB, account deletion), [pixellift_r0b_rules.md](pixellift_r0b_rules.md).

## What exists today

| Piece | Where | State |
| :--- | :--- | :--- |
| First name | Cognito `name` attribute, from Sign in with Apple (first sign-in only) | Built. Shown in the Home greeting, Settings and Profile |
| Profile screen | `Features/Profile/ProfileView.swift` | Built. Shows the name or "Signed in with Apple", plus the hidden email |
| Character sprite | Amendment R8: 48×48, 8 facing directions | Art scope decided; not built |
| Character tab and Legacy | Amendment R12 | Decided; not built (E2.3) |
| Share card | Brief G5: a PNG through the iPhone share sheet, weights and exercise names hidden | Decided; not built (E2.3) |
| Anything another user can see | None | The brief lists leaderboards, PvP, guilds and live feeds as non-goals. The backend serves only the user's own backup |

## Conflicts to settle first

1. **"Public" against the brief's non-goals.** The brief rules out "leaderboards, PvP, raids, guilds and live feeds", and it chose the share card because the author wants "a low-pressure reason to engage with people". A profile that others can look up is a step toward a social feed. Superseding that needs a JBN-decision, in the amendment's Supersedes format.
2. **Derived state against a stored profile.** The amendment says RPG progress is never stored (`progress = score(diary, rules_version)`). A profile that other people read has to sit on a server, so it would be a **published snapshot**: a copy, made by the phone's scorer, of a few fields at one moment. It is never read back as the source of truth.
3. **Apple's rules for user content.** Once users can see each other's usernames or photos, App Store Review Guideline 1.2 asks for a way to filter, report and block content, and a published contact. A photo avatar or a free-text username triggers this; a preset avatar and an invite-only friend list keep it small.
4. **Honesty.** The phone computes the snapshot, so a user who edits their diary can show any level. The amendment already accepts honour-based limits ("Restoring an older export, or logging fake workouts, defeats it").

## Decisions needed

| # | Question | Options | Recommendation |
| :--- | :--- | :--- | :--- |
| UP-Q1 | Who can see the profile? | A: only me, plus the share card; B: friends I invite; C: anyone | **B, invite-only friends** |
| UP-Q2 | Username | A: first name only; B: a unique handle (@name) | **A for v1** |
| UP-Q3 | Avatar | A: the character sprite; B: a photo upload; C: preset icons | **A, the character sprite** |
| UP-Q4 | Which RPG fields others see | Pick per field | **Level, job and tier, class, workouts this month. Hidden: vitality, Legacy, weights, exercise names** |
| UP-Q5 | How the profile reaches the server | A: the phone publishes a snapshot; B: the server scores the backed-up diary | **A, the phone publishes** |
| UP-Q6 | When it ships | After R2 (Character tab), or with it | **After R2, in a later release** |

### UP-Q1. Who can see the profile?

Example: the author reaches level 12 Paladin and wants two gym friends to see it.

| | A: only me, plus the share card | B: friends I invite (recommended) | C: anyone |
| :--- | :--- | :--- | :--- |
| How friends see it | The author sends a share card picture through Messages | Friends who accepted an invite code open a Friends list and see the author's card, kept current | Anyone searches "@jesse" and sees the card |
| Backend | None (brief as written) | A profile item per user, invite codes, a friends list, two or three endpoints | As B, plus search, rate limits and abuse handling |
| Apple Guideline 1.2 | Doesn't apply | Small: block a friend, report, contact | Full: filtering, reporting, blocking, moderation |
| Fits the brief | Yes | Supersedes the "no social" non-goal in a small way: 1-5 known people | Supersedes it fully; close to a leaderboard |
| Cost | Already planned (E2.3) | Medium | High |

B keeps the brief's aim, a low-pressure reason to engage, while staying current, which a picture can't. A is the zero-cost fallback.

### UP-Q2. Username

Example: two testers are both called "Alex".

| | A: first name only (recommended for v1) | B: unique handle |
| :--- | :--- | :--- |
| What friends see | "Alex · Level 9 Fighter". Two Alexes are told apart by the avatar and the invite they accepted | "@alex_lifts · Level 9 Fighter" |
| Needs | Nothing new: the Cognito `name` already exists. An "Edit name" row covers users who hid their name | A uniqueness index, reserved words, a profanity filter, a rule for changing it, and moderation |
| Needed for | Invite-only friends (UP-Q1 B) | Search (UP-Q1 C) |

### UP-Q3. Avatar

| | A: character sprite (recommended) | B: photo upload | C: preset icons |
| :--- | :--- | :--- | :--- |
| What it is | The character's current appearance (job, tier), derived like everything else | A picture from the camera roll | A choice among about 12 drawn icons |
| Changes on its own | Yes, as the character levels | No | No |
| Storage | None: a few IDs in the snapshot | S3 bucket, resizing, deletion on account delete | None: an ID |
| Moderation | None | Needed (Guideline 1.2) | None |
| Dependence | Needs the sprite art (amendment R8) | None | Needs icon art |

The sprite is already the game's identity, so it costs no new art or storage. Before R2 ships, a Jobless silhouette stands in.

### UP-Q4. Which RPG fields others see

Each field is a switch in the profile settings. Proposed defaults:

| Field | Default | Why |
| :--- | :--- | :--- |
| First name and avatar | Shown | Identity |
| Level | Shown | The brief's share card leads with it |
| Job and tier ("Starter Paladin") | Shown | Same |
| Class | Shown | Same |
| Workouts this month | Shown | Attendance, the brief's main signal |
| Vitality state | **Hidden** | A visible "Dying" or "Critical" to friends is the shame the brief's wording rule forbids |
| Legacy (past characters) | **Hidden** | A dead character on show is the same problem |
| Weights, exercise names, program | **Hidden, no switch in v1** | The brief's G5 hides them by default; nothing here needs them |
| "rules v1 · date" | Always | As on the share card, so an old snapshot explains itself |

### UP-Q5. How the profile reaches the server

| | A: the phone publishes a snapshot (recommended) | B: the server scores the backed-up diary |
| :--- | :--- | :--- |
| How | After each scorer run that changes a shown field, the phone sends `PUT /v1/profile` with a small JSON: name, avatar IDs, the shown fields, rules version and time | A Lambda runs the Rust core on the user's backed-up events |
| Same rules as the phone | Yes: the phone's own scorer made it | Yes, if it runs the same Rust core build, but two deployments have to stay on the same version |
| Works with backup off | Yes, publishing is separate | No |
| Honesty | Honour-based | Still honour-based: the diary itself can be edited |
| Cost | One small item per user | A scorer in Lambda, run on every backup |

The snapshot is display data only. Nothing reads it back into the app's progress.

### UP-Q6. When it ships

The profile shows R2's fields (job, tier, class, sprite), so it can't come before R2. Recommendation: a release after R2, so the Character tab and share card are tested by the author first. That release also needs the public-beta items (account deletion deployed, privacy policy, Apple review), because friends are other Apple accounts.

## Sketch of option B (if chosen)

These details are **[Proposed]** and only matter if UP-Q1 is B.

* **Data:** one DynamoDB item per user, `PROFILE#<sub>`, holding the snapshot (at most about 1 KB), separate from the backup partition. One item per friendship, `FRIEND#<a>#<b>`, written when an invite is accepted.
* **Endpoints** (behind the existing Cognito authorizer):
    * `PUT /v1/profile`: the caller's snapshot.
    * `POST /v1/friends/invite`: returns a short code that expires in 48 hours.
    * `POST /v1/friends/accept`: takes a code and creates the friendship.
    * `GET /v1/friends`: the caller's friends' snapshots.
    * `DELETE /v1/friends/<sub>`: remove or block.
* **Limits:** at most 10 friends (the brief's 1-5, with margin); invite codes are single-use.
* **Account deletion:** `DELETE /v1/account` also deletes the profile item and every friendship item.
* **Privacy label:** adds "Name" and "Other user content" as data linked to the user.
* **Report and contact:** a "Report" action on a friend's card that sends an email to the developer address, plus the block action above.

## Not in this proposal

* Leaderboards, rankings, feeds, comments, likes, challenges between users.
* Searching for users.
* Push notifications about friends.
* Showing workouts, weights or programs to anyone.
