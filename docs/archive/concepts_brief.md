# Workout Program Importer and Offline Logger (Epic 1, with Epic 1b Backup)

* **Author:** Jesse Ngolab
* **Date:** 2026-11-17 (revised after Goldfish review round 2)

## Overview

An iOS app that turns a coach's workout program into something you can track set by set at the gym.

**Epic 1 runs on the phone only.** It imports a program from a spreadsheet (`.ods` or `.xlsx`) or from a PDF that has a real text layer. A rule-based parser written in Rust reads the file, with no LLM of any kind. The user checks and fixes the parsed program on a review screen before it is saved. Logging sets works fully offline on one iPhone. Epic 1 ships to 1-5 non-paying users through TestFlight.

**Epic 1b adds a push-only backup to AWS** (Rust Lambda, DynamoDB, Cognito). Its main purpose is the author's goal of learning AWS. The AWS bill must stay at $0.

The app is built by one developer. It is also a learning project with three explicit goals: learn Rust, learn Swift, and learn AWS. That is why the app uses SwiftUI on top of a Rust core, connected through UniFFI (a tool that generates Swift bindings for Rust code).

Long-term vision (later epics): import photos, screenshots, scanned PDFs and handwriting; support 24 set schemes (Myo-Reps, EMOM, Tabata and others) without flattening them into plain sets; match exercises to a database with start and end position images; suggest weights; catch PRs during the session; summarize each session; and keep training next to food, sleep and weight in one daily diary.

### Terms

* **Spreadsheet:** an `.ods` or `.xlsx` file.
* **Text-layer PDF:** a PDF where the program pages have embedded text. The rule applies per document: pages without text (for example cover images) are skipped and listed in the ParseReport. A document is refused only if no program table is found.
* **File type:** `.ods`, `.xlsx` or PDF.
* **Coach layout:** how a file arranges its program (where days, exercises, sets and reps sit).
* **Template profile:** a saved mapping for one coach layout. Not in epic 1 unless the open parser question decides otherwise.
* **Set scheme:** a training method with its own rules for how a session runs (straight sets, giant sets, Myo-Reps, EMOM).
* **Set type:** a coach's label on a set, such as Power, Muscle or Burn. It is a label, not a set scheme.
* **Giant set:** 2 or more exercises done back to back with a shared set count. A1/A2-style labels are a separate notation and are out of epic 1.
* **Technique:** a modifier on a set, such as rest-pause, drop set or slow negatives. It is shown and logged as a note. When a technique has its own session rules (Myo-Reps), it is a set scheme instead.
* **Day section:** the region of a sheet or page that holds one day's exercises.
* **Training cycle:** a run of weeks in a program.
* **Block:** used only for the data model's `Block` type (see Epic 1 blocker 1).
* **Rule-based / deterministic:** the same input always gives the same output. This is what makes "no LLM" testable.
* **ParseReport:** the list of everything the importer could not read, skipped, or was unsure about. It is shown on the review screen and kept on the phone.

## Analysis

### Method and verification status

Seven independent reviewers looked at the concept through different lenses, in two rounds. They had no access to the conversation and could not open URLs. Round 1 reviewed the first hypothesis. Round 2 reviewed the brief after the author's decisions and the file audit.

Most prices, free-tier figures and Apple rules come from model memory and are marked "(verify)". The exception is the AWS account-plan facts, which were checked against AWS pages on 2026-11-17. The file audit was done by extracting the actual contents of the sample files.

### Current state

* **Epic 1 is ready for `/egm-draft`.** The author settled all five round-2 blockers:
  * the data model (counted groups)
  * the logged-set event shape (with correction events and off-program exercises)
  * week and day handling (next day in order)
  * the accuracy bar
  * the storage owner (SwiftData)

  The remaining open questions can be settled during drafting.
* **Epic 1b has three design blockers.** They don't block epic 1, but they must be settled before a 1b draft:
  1. anyone with an Apple ID can sign up
  2. how the Lambda learns the caller's user ID
  3. the account's Lambda concurrency quota
* **The infrastructure is not the risk.** At 1-5 users, normal load is about 32,000 set logs a year (about 7 MB) and under 10,000 backup calls a month. That is 3-4 orders of magnitude below the AWS free limits. The risks are parse accuracy, scope size for a solo developer learning two languages, and getting the stored data shape right before 1b uploads it.

### File audit (done 2026-11-17)

The author supplied 16 files in `workout_samples/`. Five `Jesse-Ngolab-V2*.ods` files are byte-identical, so there are **12 unique files in 8 groups**. Group E is excluded, which leaves **11 files in 7 groups in scope**. F and G come from the same website and share a page style, but their tables are built differently, so they count as two groups.

| Group | Files | File type | Source |
| :--- | :--- | :--- | :--- |
| A | `Jesse-Ngolab-V2` to `V6` (5 unique, 2021-2024) | `.ods` | Written for the author by the author's coach |
| B | `8 Week Mass Building Hypertrophy` | `.xlsx` | LiftVault (a site that turns free programs into spreadsheets) |
| C | `Power Muscle Burn 5-Day` | `.xlsx` | LiftVault |
| D | `Barbell Medicine Free Strongman` | `.xlsx` | LiftVault |
| E | `Dan John 40 Day Program` | `.xlsx` | LiftVault. **Excluded by author decision.** |
| F | `upper_lower4day.pdf` | PDF, 1 page | Muscle & Strength web page saved as PDF |
| G | `6weekhighintensityfunctionaltrainingworkout.pdf` | PDF, 1 page | Muscle & Strength (same site as F) |
| H | `3-day-strength-program-1.pdf` | PDF, 9 pages, 11 MB | A personal trainer's sample program |

Layout of each group:

* **A:** one sheet per topic. Sheets: `Reminders`, `Nutrition` (meals with protein, carbs, fat and calories), `Training_#1`, `Split_Training` (cardio schedule) and `food_reminder_sheet`. On `Training_#1`:
  * Day headings look like `Monday:Chest Day` or `Thursday: Shoulder`.
  * Each row has the exercise in column 1 and free-text sets and reps in column 2, for example `4sets 12,10,8, 6 reps`, `4sets 15reps` or `4sets 12-15reps`.
  * Each version has a different focus, named in a banner row near the top: V2-V3 straight sets; V4 `SUPERSETS`; V5 `DROPSETS and SUPERSETS`; V6 `Straight SETS andGiant Sets`.
  * **Supersets (2 exercises) and giant sets (3)** sit in one cell with a shared set count. Examples: `BB Row - Wide Lat Pull Down` (V4), `SUPERSET:Leg Extension - DB Walking Lunges` (V5), `Seated V-bar Row - Wide Lat pull Down - Reverse Grip Lat pulldown - 7reps each` (V6). Separators vary: ` - `, `-`, ` & `, `, `. A `SUPERSET:` prefix appears in V5 only.
  * **Drop sets are added after the prescription:** `4sets 12,10,8, 6 reps - 1 Dropset (15reps)` (V5). Here ` - ` means "then one extra set", not a separator between exercises.
  * **Reps can sit inside the exercise cell:** `Cable Cross Over (15 reps High) & (15 reps Low) Total of 30 reps` with `4sets` (V5), and `Cable Cross Over (High to low) 7reps for Upper Chest - 7reps for Mid Chest - 7reps for lower chest` (V6).
  * **Program-wide notes:** `Rest: one minute` and `Warm up: 10mins treadmill (Walking) and warm up your rotator cuff`.
  * **Section labels:** `BICEPS:`, `TRICEPS:`, and `BICEPS - TRICEPS`. The last one contains ` - ` but is not a superset.
  * **Raw names have typos** (`Roamnian Deadlift`, `Seated Cald Raise`, `Peck Deck`), which is one more reason to keep names raw.
  * Not used in group A: RPE, set types, set ranges, time, distance, alternatives, and prescriptions that change by week.
  * There is no header row, and the template changed between V2 and V6.
* **B:** one day section per day, with the header `Exercise / Sets / Reps / Rest / Technique / Wk1..Wk8`.
  * Reps are listed per set (`12, 10, 12`) and rest is given (`90 sec`).
  * The Technique column applies to the last set (`Final set: Rest-Pause`).
  * The Wk1 to Wk8 columns are empty log columns.
* **C:** one day section per day, with the header `Exercise / Set Type / Sets / Reps`.
  * Set types are Power, Muscle and Burn.
  * Set ranges (`2-4`) and rep ranges (`6-12`) appear, and so does `40 total (rest-pause)`.
  * Rest days appear as rows (`Day 4 - OFF`).
* **D:** week heading, then day heading, then exercise rows, for 6 weeks with prescriptions that change each week.
  * The whole prescription sits in one cell, for example `6 reps @ RPE 6, 7, then RPE 8 x 2 sets`.
  * It also uses distance (`120 ft x 4 sets`), time (`20-30 secs x 4 sets`), a timed AMRAP (`7 minute AMRAP`) and reps within a time limit (`6-8 reps in 60 secs`).
  * Suggested loads are calculated from 1RMs on a Setup sheet.
* **E:** transposed. Each row is a workout and each column is an exercise, and the exercise names are formulas pointing at a Setup sheet.
* **F:** rows like `Bench Press 3 6 - 12`.
  * Footnote markers (`*`, `**`) link to notes such as `*3 sec negative`.
  * It also has time (`Planks 3 60 sec`) and alternatives (`Pull Ups or Machine Rows`).
  * Day numbers skip (1, 2, 4, 5), and the page includes site navigation text.
* **G:** the table columns change from day to day (`Exercise / Sets / Reps / Rest`, `Exercise / % Max Effort / Reps`, and others).
  * It uses effort as a percentage of max (`65-75%`), `Failure` as a rep target, and `-` meaning "not applicable".
  * It has distance (`400 Meters`), time (`30 Seconds`), circuits ("5 rounds for time"), an AMRAP over 25 minutes, and a ladder (`8` sets, `12, 10, 8, 5, 5, 4, 8, 10`, "once every two weeks").
* **H:** pages 4-6 each hold one table per day: `Exercise / # of Reps / # of Sets`.
  * It uses each-side reps (`8e-10e`), set ranges (`3-4`), time (`20-30 sec`) and alternatives.
  * The other pages are prose or images.

Findings:

1. **There are 7 layouts in scope, so a single generic guesser would fail.**
2. **The author's real coach files are `.ods`.** That format was added to epic 1.
3. **Four of the five spreadsheets come from LiftVault and are cleaner than typical coach work.** The 3 PDFs come from 2 independent sources.
4. **Before G2 was rewritten, it targeted notation that no file uses:** A1/A2 labels, RIR and 4-digit tempo. G2 now matches the files.
5. **Every file mixes program sheets with other sheets.** The importer has to pick out the training sheets. A name match on "Training" would wrongly pick group A's `Split_Training` cardio sheet.
6. **The Excel date trap did not occur in these files.** Rep ranges are stored as text. Keep date detection as a defensive check.
7. **PDFs need positioned text.** Plain `page.string` fails:
   * It returns H's table column by column.
   * It interleaves G's two-column info block.
   * F and G put a whole table row on one text line, so the line must be split into columns using the header words' x-positions.

   Rebuilding rows from line positions restored H page 4 exactly. Splitting F and G by header x-positions has not been shown yet.
8. **Groups A, B and D contain data later epics can use:** a coach meal plan with macros (diary epic), 1RM-based loads (progression epic) and log columns (history import).
9. **Licensing and privacy.** Groups B to H are third-party content. Group A was written for the author and includes a personal nutrition plan. Keep all of them, and any test fixtures made from them, out of any public repository.

### Open risks: Epic 1

#### Blockers

**1. The data model must be rewritten to express G2.** *(All 7 lenses. Status: decided by the author: adopt the counted-group model below. Burn's `40 total` stays open until milestone L1.)*

A plain "one record per prescribed set" model fails on G2:

* A set range (`2-4`) can't be stored as a fixed number of records.
* `40 total (rest-pause)` has no known set count.
* Time and distance targets need logged duration and distance, not just reps and load.

Proposed shape (round-2 inventive-catalyst; design and implementation-readiness proposed similar ones):

* Store sets as counted groups.
* A straight set is a block with one exercise, so straight sets and giant sets share one variant.
* Only things that change how the logger behaves get their own enum variant. Labels stay strings.

```
Program      { schema_version, title, default_rest: Option<Rest>, weeks: Vec<WeekTemplate>, src }
WeekTemplate { applies_to: WeekRange /* 1..=8, 3..=3, or Open */, days: Vec<Day> }
Day          { label: String, rest_day: bool, blocks: Vec<Block>, src }
enum Block   { Exercises { title: Option<String>, slots: Vec<Slot>, rest: Option<Rest> }, // 2+ slots = giant set
               Raw { text }, Unknown { kind: String, raw: String } }
Slot         { options: Vec<ExerciseName> /* 2+ = "X or Y" */, sets: Vec<SetGroup>, notes, src }
SetGroup     { count: Count, target: Target, per_side: bool, intensity: Option<Intensity>,
               label: Option<String> /* Power | Muscle | Burn */, technique: Option<Technique>, src }
enum Count     { Exact(u8), Range(u8, u8), Open }
enum Target    { Reps(Qty), TotalReps(Qty), Failure, Seconds(Qty), Distance(Qty, Unit), None, Unparsed(String) }
enum Intensity { Rpe(Qty), PercentEffort(Qty) }
Technique    { applies_to: AllSets | LastSet, text: String }
Qty          { lo: u16, hi: u16 }
```

How the audited notation maps onto it:

* `RPE 6, 7, then RPE 8 x 2 sets` becomes three set groups: 1 set @ 6, 1 set @ 7, 2 sets @ 8.
* `40 total` becomes an open count with a total-reps target. The lighter option is a `Raw` block.
* `Rest: one minute` is copied into each block when the file is parsed, so the logger needs no inheritance logic.
* Section labels like `BICEPS:` become the block title.
* `-` becomes `Target::None`.
* A ladder is a per-set rep list, with "once every two weeks" kept as a note.
* No in-scope file prescribes a load, so prescribed load is dropped from the model. Logged load stays.

Forward compatibility:

* serde drops unknown *fields* by default, but an unknown *enum variant* makes the whole program fail to load. `#[serde(other)]` only works on variants with no data, and it throws the data away.
* Add an `Unknown { kind, raw }` variant with a custom deserializer.
* The program document carries its own `schema_version`, and Rust upgrades older documents when it decodes them. SwiftData migrations (`VersionedSchema` plus `SchemaMigrationPlan`) cover only the Swift-side records (see blocker 5).
* Test decoding every earlier program-document version and opening every earlier SwiftData schema.

Before drafting, add a table that maps every G2 notation and every audited file to a field in the model.

**2. The logged-set event shape.** *(Implementation-readiness, design, codebase-details, inventive-catalyst, zoom-out, comprehension. Status: decided by the author: adopt the shape below, with `SetCorrected` and `SetVoided` events, and allow exercises that aren't in the program.)*

Logged sets are events that never change, and epic 1b uploads them as they are. Their fields are therefore the backup format. A wrong shape now means the data migration the plan says must not happen.

* Suggested shape: `SetLogged { event_id, session_id, program_version_id, day_ref, slot_ref, member_index, round_index, set_index, chosen_alternative, performed { reps, load, unit, duration, distance, rpe, done/skipped, note }, prescription_snapshot { schema_version, raw, parsed }, logged_at_utc, tz_offset }`.
* Users will mistype weights. Add `SetCorrected` and `SetVoided` events that point at the original event. The current state is built by applying all events in order.
* Storing the member and round index lets the UI log a giant set either per exercise or per round, with no data migration either way.
* **The user can log an exercise that isn't in the program** (author decision). For such an event, `slot_ref` and `member_index` are empty, and the event carries `exercise_name` (raw text) and `prescription_snapshot = None`. The session screen has an "Add exercise" action that asks for a free-text name.

**3. Week, day and session semantics.** *(Implementation-readiness, design, inventive-catalyst, comprehension. Status: decided by the author: the next day in order.)*

The files use weeks in four different ways:

* A, C, F and H repeat one week with no set length.
* B has one template plus empty Wk1 to Wk8 log columns.
* D has 6 weeks with different prescriptions.
* G says "6 weeks" and has a ladder done "once every two weeks".

Day identity also varies: a weekday in A, a number elsewhere, and F skips numbers.

Proposed:

* Use `WeekTemplate { applies_to: WeekRange }`. B is one template for weeks 1-8, D is six one-week templates, and A is one template with an open range.
* Identify a day by its position plus its source label. A weekday is a display label only.
* Each session records its week and day. The user picks the day to log.
* B's Wk columns are ignored. Any filled cells are listed in the ParseReport.
* **The app offers the next day in order** (author decision), not the calendar weekday. For group A, that means Monday's workout, then Tuesday's, through Friday's, and then back to Monday. The weekday names are only labels. Rules this implies:
  * A day counts as done when the user taps "Finish session", even if some sets were skipped. Otherwise a half-done session would block the sequence.
  * A missed gym day doesn't skip a workout. If the user doesn't train on Wednesday, Wednesday's workout is still next.
  * The user can pick a different day by hand (for example, to swap two days). The next suggestion then continues from the day just finished.
  * The user can mark a day as skipped without logging.
  * Wrapping from the last day back to the first adds 1 to the week counter, stored on each session. For multi-week programs (group D, in L1), the week counter picks the matching `WeekTemplate`.
  * Rest days (`Day 4 - OFF`, in L1) are shown in the sequence but need no session.
  * Position in the sequence is computed from the session events, not stored as a separate value, so it can't get out of step with the log.

**4. The accuracy bar.** *(Zoom-out, design, implementation-readiness, comprehension. Status: decided by the author: the example bar below.)*

Without a number, G0 and M2 can't be called done. Epic 1 covers one layout (group A, 5 versions). Example bar:

* 0 rows silently dropped in V2-V6.
* Every unreadable item listed in the ParseReport.
* At least 95% of prescription fields correct on V2-V5, the files the parser was built against.
* V6 (the unseen file) reported separately: count the fields it got wrong and the parser changes needed to fix them.
* At most 5 review edits per file. Reps written inside the exercise cell are expected to be flagged and don't count as failures.

L1 and L2 each set their own bar per layout. Rows using out-of-scope schemes (in D and G) are expected to become `Raw` blocks.

Expected outputs are stored as versioned `insta` YAML snapshots of the import draft plus the ParseReport.

**5. Local storage owner.** *(Status: decided by the author: SwiftData, chosen for faster iOS-only development. Reviewers had leaned toward Rust `rusqlite`.)*

Consequences:

* **Minimum iOS version is 17**, the first release with SwiftData.
* **Rust is a stateless parser.** It owns the file parsers and the program model, and stores nothing. The learning goal for Rust narrows to parsing and the model; the epic 1b Lambda adds more.
* **Store each program version in SwiftData as an opaque JSON document,** produced by Rust and tagged with `schema_version`. Don't map the model's enums (`Block`, `Target`, `Count`) onto SwiftData attributes. Enums with associated values in SwiftData Codable attributes have had bugs (verify), and mapping them would put the program schema in two languages. To display a program, Swift asks Rust to decode the document into UniFFI types. Rust stays the only owner of the program schema and its upgrades.
* **Swift owns the session and event records** as SwiftData `@Model` types: sessions, `SetLogged`, `SetCorrected`, `SetVoided`, and the upload cursor. Each event's `prescription_snapshot` is the JSON copied from the program document.
* **SwiftData does not enforce immutability.** Events never change by convention: no code path updates or deletes an event row, and a test checks this.
* **Migrations:** use `VersionedSchema` and `SchemaMigrationPlan` from the first release, even when only version 1 exists. Back up the store file before each migration.
* **Epic 1b wire format risk.** The events are defined in Swift, but the Lambda is Rust, so the two can drift. Mitigation: keep one set of golden event JSON fixtures that both the Swift tests and the Rust Lambda tests use. The other option is for Rust to build the upload payload through one FFI call (`encode_events`).
* **Swift-to-Rust calls shrink** to about four: `parse_spreadsheet(bytes, file_name)`, `parse_positioned_text(doc)`, `decode_program(json)` and `upgrade_program(json)`.
* **Where the store lives:** the SwiftData store sits in Application Support, which is included in iCloud backup. Save after every logged set, so a force-quit loses nothing.

#### Major risks

* **G1 and G2 were too big for a first epic.** *(Zoom-out, design.)* *Status: resolved by the author. Epic 1 ships group A first. LiftVault spreadsheets and PDF become later milestones L1 and L2.* Two risks come with that choice:
  * **The test set is one template in 5 versions.** A parser tuned to it may break on V7. Mitigation: build the parser against V2-V5 and keep V6 back as an unseen test, scored only after the parser passes V2-V5. Expect V6 to need fixes, since its giant-set and inline-reps notation is new. That shows how much each template change costs.
  * **Epic 1 mainly serves the author.** Users 2-5 can only use it if their coach uses the same template. Anything else should be refused with a clear message, not imported badly (Q4).
* **Unknown layouts have no defined behavior.** *(Comprehension, implementation-readiness, design.)* What happens when user 2's coach uses a layout not in the test set? The options are to refuse the file, to map columns, to import it as raw text, or to use a canonical import format. See Q4.
* **The parser approach is undecided.** *(Zoom-out, design, implementation-readiness, inventive-catalyst, comprehension.)* Template profiles keyed by a header fingerprint don't fit group A (no header row, template changed V2-V6) or group G (headers change per day). There are two options:
  * 4-6 recognizers built into Rust, with no user confirmation.
  * One generic parser that splits tables at header rows and asks the user to confirm column roles. This makes the review screen's edit list grow.

  The earlier target "after about 3 imports per coach, zero edits" is a later goal, not an epic 1 goal.
* **Sheet and table rules are missing.** *(Implementation-readiness, design, inventive-catalyst.)* Proposed:
  * Score sheets by header words or day-heading patterns, preselect the best, and let the user change the selection.
  * For PDFs, keep only the rows between a header row and the first line that doesn't fit the columns.
  * Link a footnote marker to the line that starts with the same marker.
  * When nearby prose says "rounds for time", "AMRAP" or "as many rounds", import the next table as a `Raw` block.
  * Resolve ` - ` per layout and column: it separates giant-set members in A but is a spaced rep range in F (`6 - 12`). Keep one test fixture per case.
* **The positioned-text format between Swift and Rust is undefined.** *(Implementation-readiness, codebase-details, design. Applies to milestone L2.)*
  * Still unsettled: coordinate origin (PDFKit uses bottom-left), mediaBox vs cropBox, rotation, Unicode normalization (non-breaking spaces, en dashes, ligatures), and zero-size boxes for spaces.
  * PDFKit has no word-level API. `selectionsByLine()` uses the same layout analysis that scrambled H.
  * Proposed: send per-character bounds from `characterBounds(at:)` as the main data, plus font size and weight from `attributedString`, and treat line selections only as hints. Version the format: `{format_version, pages: [{index, width, height, rotation, chars: [{i, ch, x, y, w, h}]}]}`.
  * Build a macOS Swift tool that dumps this JSON, so the Rust tests can run on PDF fixtures. Re-run the PDF check on F, G and H with it. iOS and macOS PDFKit output may differ (verify).
* **`calamine` reads `.ods` differently from `.xlsx`** (verify each point). *(Codebase-details, implementation-readiness.)*
  * ODS dates and durations arrive as ISO strings, not serial numbers.
  * Merged-cell APIs are `.xlsx`-only; covered ODS cells come back empty.
  * Neither format exposes colors or fonts.
  * ODS repeated spaces and line breaks have had bugs, which matters for group A's free-text cells.

  Pass file bytes from Swift and use `open_workbook_auto_from_rs`. Detect the file type from the zip's `mimetype` or content-types entry, not the extension. Make the cell grammar tolerant of extra whitespace, and keep one test per V2-V6 file.
* **Rust panics can crash the app.** *(Codebase-details.)* A panic in a UniFFI function that doesn't return an error crashes the app, because the generated Swift uses `try!`. In functions that do return errors, a panic arrives as a generic "rust panic" error (verify). Every entry point returns `Result<T, CoreError>`, and parser entry points are wrapped in `catch_unwind`. Don't set `panic = "abort"`.
* **Bad imports by users 2-5 can't be diagnosed.** *(Codebase-details.)* Coach files are never uploaded. Add an "Export diagnostics" Share Sheet action that runs only with the user's consent. It shares the ParseReport, the positioned text or cell grid, the parser version and the build number. Each report becomes a new test fixture.
* **Restore affects epic 1.** *(Implementation-readiness, design, structural, codebase-details.)* If epic 1b restores data onto a new phone, every piece of state must be an event from the first logged set. Q5 must be answered before the logging milestone.
* **Editing a program can break history.** Saved program versions never change, an edit creates a new version, and each log copies its prescription. G3 and G4 commit to this.
* **The review screen can grow into a program editor.** Limit the edits:
  * fix a field
  * merge or split a giant set
  * pick or fix an alternative
  * delete a row
  * add a missing set
  * change which sheets are imported

  Each value shows where it came from (sheet/row/cell or page/line). Text the parser couldn't read is highlighted, never silently dropped. Reviewers suggest editing the raw line with a live preview instead of a form for each of about 15 notations (Q7).
* **The build toolchain will eat time.** The chain is Rust, UniFFI, XCFramework and Xcode.
  * Pin `uniffi` together with its bindgen version; it is pre-1.0.
  * Package with proc-macros or `cargo-swift`, for `aarch64-apple-ios` and `aarch64-apple-ios-sim`, and set `IPHONEOS_DEPLOYMENT_TARGET`.
  * Keep the Swift-Rust boundary to about 8 coarse calls with flat data types.
  * Get a Rust "hello world" running in SwiftUI in week 1.
* **Imported files are untrusted input.** Fuzz the parser and allow files up to about 25-50 MB, so H's 11 MB fits. Cap the decompressed size and the number of zip entries.
* **Only iOS device backup protects data before epic 1b.** That protection exists only if iCloud backup is on. Reviewers suggest a manual JSON export through the Share Sheet in epic 1. The same format can be used for restore and as 1b test data.

#### Smaller points

* Store load as integer grams or a decimal, never as a floating-point number. Keep the unit the user entered.
* Store timestamps in UTC plus the timezone offset. Take the session date from local time.
* Every parse error names the location and the raw text, for example "Row 14: could not read reps '8ish'".
* Log on the device with `os.Logger`, using the categories import, ffi, db and sync. Check MetricKit and TestFlight crash reports before each build.
* Repository layout: one repository with `core/`, `ffi/`, `ios/` and `backend/`. The working directory holds only a PyCharm sample `main.py` and `.venv`, which can be deleted.
* TestFlight: external testers need Beta App Review; internal testers must be App Store Connect team members (verify). Builds expire after 90 days.

### Open risks: Epic 1b

#### Blockers (they don't block epic 1)

**1. Anyone with an Apple ID can get AWS credentials.** *(Codebase-details, design, zoom-out, implementation-readiness, inventive-catalyst.)*

A user pool that federates Apple creates a user on first sign-in. Anyone who pulls the pool IDs out of the app can get credentials that pass the `AWS_IAM` check. They could then trip the kill switch and turn off backup for real users. The 1-5 invited users limit is not enforced by anything.

Fix:

* Turn off guest identities and the basic (classic) flow in the identity pool.
* Only users in an admin-managed `invited` Cognito group get the role that can call the backup. Reviewers prefer role mapping by group over a pre-sign-up trigger, because the Apple user ID is unknown until the first attempt.
* Scope the role to `lambda:InvokeFunctionUrl` on the one function, with the condition `lambda:FunctionUrlAuthType = AWS_IAM`.

**2. The Lambda may not receive a trustworthy user ID** (verify). *(Codebase-details, design.)*

With `AWS_IAM`, no token reaches the function. For identity-pool credentials, the caller's ARN ends in the fixed name `CognitoIdentityCredentials`, and AWS example events show `cognitoIdentity: null`. The first task of milestone M6 is a spike: sign one request from the simulator and log the raw event. If the identity ID is missing, choose one:

* (a) Keep IAM as the billing gate, and send the user-pool ID token in a header that the Lambda checks with `jsonwebtoken`. Forged requests still never run the function.
* (b) Have the phone write to DynamoDB directly. The policy condition `dynamodb:LeadingKeys = ${cognito-identity.amazonaws.com:sub}` then handles identity (see Alternatives).

**3. The concurrency quota may block reserved concurrency** (verify). *(All lenses.)*

* New accounts often have a total concurrency quota of 10. Lambda keeps a minimum unreserved pool, so reserving 1 can be refused. Setting 0 (the kill switch) should still work.
* Concurrency limits how many copies run at once, not how many requests arrive. One copy running for 10-50 ms can serve about 1.7M to 8.6M requests a day.
* If every other layer fails, the worst case is about 26M requests a month, roughly $5 plus CloudWatch Logs ingestion.
* Add an M6 step: check `GetAccountSettings` and request a free quota increase if needed.

#### Major risks

* **The kill switch has failure modes** (verify the AWS behaviors). *(Design, codebase-details, implementation-readiness, zoom-out, inventive-catalyst.)*
  * **Alarm period:** a daily period may only act after the UTC day closes. Use a 1-hour period with a threshold of about 300-500 calls. Normal peak use is at most 200 calls x 5 devices = 1,000 a day.
  * **Missing data:** set `TreatMissingData=notBreaching`, or the alarm sits in INSUFFICIENT_DATA while idle.
  * **Silent failure:** add an email subscription to the SNS topic, plus an alarm on the kill-switch function's `Errors`.
  * **Transition only:** the alarm acts only when it changes to ALARM. The re-enable steps must reset the alarm and set concurrency back to 1.
  * **Deploy drift:** the next `sam deploy` or `cdk deploy` resets concurrency and quietly turns the function back on. Make deploy check a "killed" SSM parameter.
  * **Visibility:** also alarm on `Throttles` and `Url4xxCount`, because `Invocations` doesn't count throttled calls.
  * **Client:** treat a lasting 429 as "backup paused". Keep the unsent events, back off, and show the state.
  * **Logs:** use JSON log format with log level WARN, because log ingestion is a cost path the kill switch doesn't cover.
  * **Simpler trigger:** a CloudWatch alarm may be able to invoke a Lambda directly (verify). That would remove SNS from the trigger path; keep SNS for the email.
* **The guardrail is now about as big as the backup it protects.** *(Zoom-out, inventive-catalyst, design.)* The `AWS_IAM` gate (with an allowlist) and the kill switch can each keep the bill at $0 on their own. *Status: decided by the author: keep the Lambda with the full guardrail, for the Lambda learning goal and for defense in depth. The failure-mode fixes above are part of that design.*
* **Credits can hide spend from the $1 budget** (verify). Set the budget to exclude credits and refunds. Create the AWS account only when M6 starts, because the Free plan's 6-month clock starts at sign-up.
* **Signing and credentials need a design.**
  * The flow is: Cognito hosted login with PKCE in `ASWebAuthenticationSession`, then user-pool tokens, then `GetId` and `GetCredentialsForIdentity`, then 1-hour credentials, then a SigV4 signature on each request.
  * Clock skew over about 5 minutes causes 403 errors.
  * The refresh token defaults to 30 days (verify). Set it longer, or accept signing in again after 30 days away.
  * Reviewers suggest Rust signs with the standalone `aws-sigv4` crate through UniFFI, and Swift `URLSession` sends the request. That avoids bundling a TLS stack and the AWS SDK.
  * The user sees Cognito's web sheet, not Apple's native sign-in sheet. Setting it up needs an Apple Services ID, a key and a domain.
* **Permission details show up only as 403 errors** (verify). The identity pool's session policy may not allow `lambda:InvokeFunctionUrl`. New Function URLs may also need `lambda:InvokeFunction` with the condition `lambda:InvokedViaFunctionUrl`. Make both checkpoints in the M6 spike.
* **"Conditional puts in batches of 25" isn't possible.** `BatchWriteItem` takes no condition expressions. Events are immutable and keyed by phone-generated IDs, so a plain overwrite is already safe against duplicates. Retry `UnprocessedItems` with backoff. Restore must be paged: it has to stay under the Function URL's 6 MB response limit and the 25 RCU read limit.
* **User IDs are tied to the identity pool's lifetime.** If infrastructure-as-code recreates the pool, every user ID changes and the backups are orphaned. Set `DeletionPolicy: Retain` on the user pool, identity pool and table. Key schema: partition key = identity ID, sort key = event ULID.
* **The Lambda should not parse the full domain types.** If it did, every model change would force a backend redeploy. The Lambda checks only an envelope (user ID, event ID, `schema_version`, event type, opaque payload). Only the envelope crate is shared with the Lambda.
* **Apple token revocation has no path under Cognito federation** (verify). App Store guideline 5.1.1(v) requires in-app account deletion and revoking the Apple token. Cognito holds the Apple tokens, not the app. This only matters for an App Store release (Q16).

### Contradictions and how they are resolved

Each entry has a status: Decided, Proposed or Open.

* **Parser coverage vs parser complexity.** *(Proposed.)* Split the parser into layers that can each be tested alone:
  1. file to a neutral grid or positioned text
  2. grid to rows and column roles
  3. cell text to prescription, using a small grammar (`winnow`, `nom`, `chumsky` or `pest`)
  4. exercise names kept as raw text

  Text the parser can't read is kept as `Unparsed(raw)` and flagged. Whether layouts are built-in recognizers or a generic parser with user-confirmed column roles is still open (Q3).
* **A PDF has to be read as a table and as text.** *(Decided.)* PDFKit provides positioned text. Rust turns it into the same neutral grid the spreadsheet reader produces, so the grammar is written once. The Rust core never sees a PDF file.
* **Offline-first vs backed up.** *(Decided.)* There is one writer (one user on one phone), so conflicts can't happen. The phone is the source of truth. Epic 1b is a one-way upload of immutable events.
* **A program has to be editable and keep history.** *(Decided.)* Saved versions never change, an edit creates a new version, and each log copies its prescription.
* **Coach shorthand vs a curated exercise database.** *(Decided for epic 1.)* The coach's raw name is the exercise. There is no database matching and no aliases in epic 1.
* **Thorough review vs editing effort on a phone.** *(Open, Q7.)* Proposed: sort review items by confidence, and let the user edit the raw line with a live preview.
* **Learning breadth vs time to first use.** *(Decided.)* Epic 1 is phone-only. AWS comes in epic 1b, and no epic 1 feature depends on the cloud.

### Ideal Final Result

* The phone is the whole product. The cloud is an append-only backup the user never thinks about, and the app works forever even if the backend is deleted.
* The parser doesn't need to be perfect. The review screen catches mistakes, and every unreadable piece of text stays visible.
* Adding a new set scheme means one new enum variant, one grammar rule and one logging screen, with no data migration.
* Later goal: each correction improves the next import from the same coach layout, without machine learning.

## Goals vs. Non-Goals

* **Epic 1 In-Scope Goals:**
  * **G0:** Write the expected output for group A's 5 unique files and agree the accuracy bar (Q1). Keep V6 back as an unseen test.
  * **G1:** Import group A (`.ods`, the author's coach template) into a versioned program model. Parsing is rule-based and deterministic, with no LLM. Imports meet the accuracy bar and never drop a row silently. In scope:
    * `.ods` read from bytes with `calamine`. The file type is detected from the zip's `mimetype` entry.
    * The training sheet (`Training_#1`) is chosen by scoring day-heading patterns, and the user can change the selection. `Reminders`, `Nutrition`, `Split_Training` and `food_reminder_sheet` are skipped.
    * `.xlsx` and PDF files are refused with a clear message that support is coming in a later milestone.
  * **G2:** Support the notation group A uses. Every element keeps its raw source text. The data model is still designed for the full notation list (see later milestones), but the epic 1 parser only implements this list:
    * **Straight sets** with a single rep target (`4sets 15reps`), reps listed per set (`4sets 12,10,8, 6 reps`, `5sets 20, 15, 12, 10,8`) and rep ranges (`4sets 12-15reps`).
    * **Supersets and giant sets:** 2 or 3 exercises in one cell with a shared set count. Separators are ` - `, `-`, ` & ` and `, `, with an optional `SUPERSET:` prefix and an optional `N reps each`.
    * **Drop sets added after the prescription** (`- 1 Dropset (15reps)`), stored as one extra set group labeled with the drop-set technique.
    * **Reps written inside the exercise cell** (`(15 reps High) & (15 reps Low) Total of 30 reps`, `7reps for Upper Chest - 7reps for Mid Chest - ...`). These are kept as the slot's note with `Target::Unparsed`, and flagged for review. They are not split into sub-exercises.
    * **Program-wide notes:** the rest rule (`Rest: one minute`, copied into each block) and the warm-up note.
    * **Day headings with weekdays** (`Monday:Chest Day`, `Thursday: Shoulder`), and **section labels** (`BICEPS:`, `BICEPS - TRICEPS`) stored as block titles. They are never read as supersets.
    * **The banner row** (`SUPERSETS`, `DROPSETS and SUPERSETS`) is stored as a program note.
    * Rest is shown only, with no timer.
  * **G3:** A review screen before saving. Every value shows its source location. Low-confidence values and unreadable text are highlighted. Only the listed edits are allowed. Raw exercise names are accepted. Saving creates a program version that never changes.
  * **G4:** Set logging works fully in airplane mode, with no network or sign-in. A SwiftData store is the source of truth. Program versions are stored as Rust-produced JSON documents, and sessions and events as SwiftData models (minimum iOS 17). No data is lost on app kill, reboot or a long time offline. Each log copies its prescription. To prepare for epic 1b without a migration:
    * IDs are generated on the phone.
    * Every record carries a `schema_version`.
    * Each logged set is stored as an immutable event, and corrections are separate events.
    * There is an upload cursor: an outbox table or a local sequence number (Q5).
  * **G5:** A Rust core exposed to SwiftUI through UniFFI, with a scripted XCFramework build. Every FFI call returns a `Result`.
* **Later milestones after epic 1 (order relative to epic 1b is open, Q6):**
  * **L1 — LiftVault spreadsheets (groups B, C, D, `.xlsx`):**
    * Day sections with header rows.
    * Reps listed per set, and set ranges (`2-4`).
    * Last-set techniques (`Final set: Rest-Pause`).
    * Set types Power, Muscle and Burn, including `40 total (rest-pause)`.
    * Per-set RPE (`RPE 6, 7, then RPE 8 x 2 sets`).
    * Prescriptions that change by week (group D).
    * Rest periods and rest days (`Day 4 - OFF`).
    * Time, distance and timed AMRAPs (group D). Timed AMRAPs import as `Raw`.
    * Group B's Wk1-Wk8 log columns are ignored and listed in the ParseReport.
    * Read Me, Setup and Calculators sheets are skipped.
  * **L2 — Text-layer PDFs (groups F, G, H):**
    * Build the macOS PDFKit dump tool, define the versioned positioned-text format, and re-run the PDF check on all 3 files.
    * Swift passes per-character positioned text to Rust.
    * The text-layer rule applies per document: pages without text are skipped and reported.
    * Website navigation is ignored, and footnotes (`*3 sec negative`) are linked to their rows.
    * Notation: each-side reps (`8e-10e`), `Failure`, time, distance, effort as a % of max (stored as an intensity, not a load), "X or Y" alternatives, `-` meaning not applicable, and ladders.
    * Circuits and fixed-time AMRAPs import as `Raw`.
* **Epic 1b In-Scope Goals:**
  * **G6:** Push-only backup of logged-set events and program versions to AWS. Uploads are batched, retried with backoff, and safe against duplicates. Sign in with Apple through a Cognito user pool and identity pool, limited to invited users. Sync status is visible in the app. Restore onto a new phone only if Q5 says yes.
  * **G7:** A Rust Lambda on `provided.al2023` arm64, deployed with infrastructure-as-code (SAM or CDK), sharing only an envelope crate with the app.
  * **G8:** The AWS bill stays at $0. The full guardrail described in "Epic 1b design" applies. A $1 budget alarm that excludes credits gives the final warning. The account moves to the Paid plan before month 6.
* **Out-of-Scope Non-Goals:**
  * Scanned or image-only PDFs, photos, screenshots, handwriting and OCR.
  * Any LLM, hosted or on-device.
  * Set schemes beyond G2: Myo-Reps, EMOM, Tabata, rounds-for-time circuits, AMRAP over a fixed time, timed reps (`6-8 reps in 60 secs`), and the rest of the 24. Their rows import as a `Raw` block the user can log as notes.
  * A1/A2 superset labels, RIR and 4-digit tempo (`3-1-X-1`). No audited file uses them.
  * Transposed or formula-driven layouts like group E.
  * Suggested loads calculated from a 1RM, and prescribed loads in general.
  * `.xlsx` and PDF import in epic 1. They move to milestones L1 and L2.
  * Coach layouts other than group A's template in epic 1, unless Q4 adds a fallback. Apple Numbers files and Google Sheets links.
  * Exercise database matching, aliases and exercise images.
  * Template profiles and "zero edits after 3 imports", unless Q3 chooses the generic parser.
  * Multi-device sync, conflict resolution, real-time sync, and iPad, Apple Watch or Android.
  * Server-side parsing, or uploading source files to the server.
  * A general program builder or editor.
  * Auto-progression, PR detection, session summaries, and the food, sleep and weight diary.
  * Rest timers, tempo timers, plate calculator, analytics, charts and push notifications.
  * API Gateway, S3, VPC, custom domain, Secrets Manager, email/password sign-in and SES.
  * Web UI, admin tools, sharing with the coach, payments, and accounts beyond the 1-5 invited users.

## Alternatives Weighed

* **Swift only, with CloudKit.** CoreXLSX, PDFKit and SwiftData, with sign-in and sync built in. Least work and $0. *Rejected by author:* it defeats the goals of learning Rust and AWS. *Fallback:* if the UniFFI build is still not working after a set time box (to be chosen), switch to this.
* **Hosted LLM parsing (Claude, GPT, Gemini).** *Rejected by author for epic 1:* parsing must work with no LLM.
* **"Log in with your own Claude / ChatGPT / Gemini account."** *Rejected during ideation:* as far as known, these providers don't let third-party apps spend a user's consumer subscription. Bring-your-own API key only suits developers.
* **Apple on-device Foundation Models plus Vision OCR.** Free and offline. It needs an iPhone 15 Pro or later and has a context window of about 4,096 tokens. *Rejected by author for epic 1* (no LLM). A candidate for the later scan and handwriting epic.
* **Flutter, React Native, Tauri, or a Rust UI framework (Dioxus).** *Rejected by author:* the app is iOS only and the author wants to learn Swift.
* **iPad and Apple Watch.** *Rejected by author for now:* extra scope and multi-device conflicts.
* **Full two-way sync.** *Rejected:* one user on one phone has no conflicts to resolve.
* **AWS backup inside epic 1.** *Rejected by author:* moved to epic 1b.
* **Plain `page.string` PDF text.** *Rejected:* it scrambles H's table and G's info block.
* **Pure-Rust PDF extraction (`pdf-extract`, `lopdf`, `pdfium-render`).** *Rejected:* weak at table layout, or requires bundling a PDFium binary. `mupdf` (AGPL) and poppler (GPL) are rejected for license reasons.
* **A1/A2 labels, RIR and 4-digit tempo in epic 1.** *Rejected by author:* no audited file uses them.
* **Group E (Dan John) layout.** *Rejected by author for epic 1.*
* **Exercise database matching with fuzzy suggestions and aliases in epic 1.** *Deferred.* Raw names cover epic 1.
* **AWS Free plan.** *Rejected:* the account closes after 6 months and is deleted 90 days later.
* **API Gateway.** *Rejected:* free for 12 months only. A Function URL is free.
* **On-demand DynamoDB.** *Rejected:* the always-free capacity applies to provisioned mode only.
* **Function URL with auth `NONE`, checking the token inside the Lambda.** *Rejected:* every forged request still runs, and bills, the function.
* **Budgets alone as the cost cap.** *Rejected:* billing data lags by hours, and Budgets doesn't stop charges.
* **Sign in via an identity pool that trusts Apple directly (no user pool).** *Open alternative.* Apple's native sheet, but a re-prompt (one Face ID tap) when tokens expire after long offline periods. Fewer parts.
* **Sign in with no Cognito, checking Apple's token in the Lambda.** *Rejected:* it requires auth `NONE` (see above).
* **The phone writes to DynamoDB directly with identity-pool credentials.** *Rejected by author:* keep the Lambda with the full guardrail, for the Lambda learning goal. Four lenses had recommended this option. Keep it as a fallback if the guardrail proves too costly to run.
  * The policy allows only `BatchWriteItem`, `PutItem` and `Query`, limited by `dynamodb:LeadingKeys` to the caller's own identity ID.
  * The table is provisioned at about 5 read and 5 write units, and access is allowlisted by group.
  * Provisioned capacity throttles instead of billing, so no request count needs a cap. That removes the Function URL, sync Lambda, alarm, SNS, kill switch and drill, and it solves the identity question.
  * Costs: less Lambda learning, no server-side validation (the item format becomes the API), and signing on the phone.
  * Middle path: keep a Lambda only for account deletion.
* **Padded single Lambda** (3-second minimum run time, 128 MB, concurrency 1). *Rejected by author in favor of the full guardrail.* It caps a month at about 892,800 requests and 334,800 GB-s, so no kill switch is needed. It depends on the concurrency quota and on throttled calls not being billed (verify).
* **The ID token in a header, checked by the Lambda, behind the IAM gate.** *Fallback* if the Function URL event lacks the identity ID.
* **Paste-text import.** *Open (Q4).* One reviewer wants it required, as a single grammar and a fallback for unknown layouts. Another wants it dropped in favor of a canonical program JSON loaded from Files.
* **Asking the coach to fill in your template.** Almost no technical risk, but it depends on the coach agreeing.
* **ExerciseDB (RapidAPI).** *Rejected:* commercial license.
* **SES for email.** *Rejected:* no free allowance for new accounts, and Sign in with Apple removes the need for email.

## Key Decisions & Staging for Next Steps

### Decision log

| Decision | Source |
| :--- | :--- |
| iOS only. SwiftUI app with a Rust core through UniFFI. | Author |
| Solo developer, 1-5 users, no payments. | Author |
| Epic 1 is import, review and offline logging on the phone only. | Author |
| No LLM of any kind in epic 1. | Author |
| iPhone only, one device per user. | Author |
| Epic 1 ships group A first: the author's coach template in `.ods`. LiftVault `.xlsx` (groups B-D) becomes milestone L1 and text-layer PDF (groups F-H) becomes milestone L2. Group E-style layouts are out. | Author, after round 2 |
| G2 notation is split by milestone: group A notation in epic 1, the rest in L1 and L2, including the small prescription variants. A1/A2, RIR and 4-digit tempo wait until a file uses them. | Author, after the file audit and round 2 |
| PDF is feasible: the check passed on 3 files, provided Swift passes positioned text. It is built in L2. | File audit |
| Exercise names stay raw in epic 1. No database matching, aliases or images. | Round 2 (all lenses) |
| The AWS backup moves to epic 1b. | Author |
| The author joins the Apple Developer Program ($99/year). | Author |
| AWS spend must be $0. The account moves to the Paid plan before month 6, with a $1 budget alarm that excludes credits. Create the account when M6 starts. | Author; round 2 for the timing |
| Epic 1b keeps the Lambda with the full guardrail: IAM gate with an invited-group allowlist, hourly kill switch, reserved concurrency 1, client limits, $1 budget. Direct DynamoDB writes and the padded Lambda are rejected. | Author |
| Local storage is SwiftData (minimum iOS 17). Rust is a stateless parser and owns the program model; program versions are stored as Rust-produced JSON documents. | Author |
| Sign-in uses a Cognito user pool with Sign in with Apple plus an identity pool, limited to an invited group. | Follows from the guardrail; round 2 added the allowlist |
| The program model is the counted-group model (Epic 1 blocker 1). | Author, after round 2 |
| Logged sets use the suggested event shape, with `SetCorrected` and `SetVoided` events. Exercises that aren't in the program can be logged. | Author, after round 2 |
| Accuracy bar: 0 rows silently dropped; at least 95% of fields correct on V2-V5; V6 kept back and reported separately; at most 5 review edits per file. | Author, after round 2 |
| The app offers the next day in order, not by calendar. "Finish session" marks a day done, and the user can pick or skip a day by hand. | Author, after round 2 |

### Epic 1 staging

1. **M0 — Expected outputs.** Write the expected output for group A V2-V6 and agree the bar (Q1). V6 is the unseen test.
   *Exit:* 5 approved snapshots.
2. **M1 — Build spike (in parallel with M0, week 1).** A Rust "hello world" called from SwiftUI through UniFFI and a scripted XCFramework build.
   *Exit:* the app runs on a device and calls Rust.
3. **M2 — Model, parser and tests.** The full data model and the group A `.ods` parser, checked against the V2-V5 snapshots. Then score V6 once, and record how many fixes it needed.
   *Exit:*
   * the accuracy bar is met on V2-V6
   * every unknown cell lands in the ParseReport
4. **M3 — Offline logging.** Log against a program the M2 parser produced, loaded without the review screen. Local database, migrations and events.
   *Exit:*
   * a full session logged in airplane mode
   * no data lost on force-quit after each set
   * the upgrade test passes
5. **M4 — Review screen.** Source locations, highlighting, the allowed edits and saving a version.
   *Exit:* each group A file can be imported, fixed and saved.
6. **M5 — TestFlight.** A build for the author, and for users 2-5 if their coach uses the same template.
   *Exit:*
   * about 2 weeks of the author's real sessions with no data loss
   * a `.xlsx` or PDF file is refused with a clear message
   * the build is re-uploaded before the 90-day expiry

After M5, milestones L1 (LiftVault `.xlsx`) and L2 (text-layer PDF) follow, each with its own expected outputs, bar and TestFlight build. See Goals.

### Epic 1b design

**Backup flow.**
* Logged-set and program-version events are uploaded one way, in batches of up to 25, using `BatchWriteItem` with plain overwrites. Retries are safe because event IDs are generated on the phone.
* `UnprocessedItems` are retried with backoff.
* Sync runs at most once per app foreground or network change, with a ceiling of about 200 calls per device per day.
* Restore, if Q5 says yes, downloads pages that stay under 6 MB and replays them.

**Cost guardrail (decided by author).**

1. **Gate:**
   * The Function URL uses auth type `AWS_IAM`. Unsigned requests are rejected before the function runs, and those rejections should not count as invocations (verify).
   * Only the invited Cognito group gets a role that can call it, and guest identities are off.
2. **Kill switch:**
   * A CloudWatch alarm on `Invocations` uses a 1-hour period with a threshold of about 300-500 calls and `TreatMissingData=notBreaching`.
   * When it fires, a small Lambda sets the sync function's reserved concurrency to 0. Throttled calls should not be billed (verify).
   * SNS sends an email, and a second alarm watches the kill switch's own `Errors`.
   * Deploys check a "killed" SSM parameter, so they don't quietly re-enable the function.
   * Re-enabling is a manual step: reset the alarm, then set concurrency back to 1.
3. **Concurrency:** reserved concurrency of 1 limits how many copies run at once, not the request count. Raise the account quota first if needed.
4. **Client limits:** batching, backoff and the daily ceiling, as in the backup flow above.
5. **Final warning:** the $1 budget alarm, excluding credits.

Drill the kill switch before TestFlight:

* Lower the threshold to 10 and confirm concurrency reaches 0.
* Confirm the next call returns 429, the app shows "backup paused", and an email arrives.
* Re-enable and confirm the unsent events upload with no duplicates.
* Run a deploy and confirm it doesn't re-enable the function.

**Milestones.**
1. **M6 — AWS spike, then build.**
   * First, sign one request from the simulator and log the raw event, to check that the identity ID arrives and that the permissions work.
   * Check the concurrency quota.
   * Then build: infrastructure-as-code with `Retain` policies, sign-in, the Lambda, DynamoDB with partition key = identity ID and sort key = event ULID, upload, and restore if Q5 says yes.
2. **M7 — TestFlight with backup on,** plus the kill-switch drill and a rollback drill using Lambda aliases.

### Open questions

**Before M2 (model and parser):**
1. **Accuracy bar.** *Resolved:* 0 rows silently dropped; at least 95% of fields correct on V2-V5; V6 reported separately; at most 5 review edits per file.
2. **Storage owner.** *Resolved: SwiftData.* Still open: share golden event JSON fixtures between Swift and the Rust Lambda, or have Rust build upload payloads through `encode_events`?
3. **Parser approach.** For epic 1, the one layout points to a single built-in recognizer for group A, with no profiles (recommended; author to confirm during drafting). The choice between built-in recognizers and a generic parser comes back in L1.
4. **Users 2-5 and unknown layouts.** Epic 1 reads only group A's template. Should users 2-5 wait for L1 and L2? On an unknown `.ods` layout, should the app refuse the file (the current default), import it as raw text, or accept a canonical format (paste text or JSON)?
5. **Restore in epic 1b.** Yes or no? If yes, every state change is an event from M3 on, and epic 1 keeps an upload cursor.
6. **Order after epic 1.** *Scope resolved: group A first.* Still open: what order L1 (LiftVault), L2 (PDF) and epic 1b (AWS backup) come in.
7. **Data model details.** *Resolved:* the counted-group model is adopted. Burn's `40 total` (structured or `Raw`) is decided in L1.

**Before M3 and M4 (logging and review):**

8. **Logged-set fields and corrections.** *Resolved:* the suggested event shape, with `SetCorrected` and `SetVoided` events. Exercises that aren't in the program are allowed.
9. **Weeks and days.** *Resolved:* the next day in order. The rules are under Epic 1 blocker 3.
10. **Review editing.** Raw line with live preview, or form fields? Is review required even when the parse is clean? Does an abandoned review keep a draft?
11. **Giant-set logging.** Per exercise in order, or per round? The data model supports both.
12. **Editing after logging starts.** When a coach sends a revised program mid-cycle, is it a new version or a replacement?
13. **File entry.** Files picker, Share Sheet, or both? Is the original file kept on the phone or discarded?
14. **Manual export.** Add a JSON export in epic 1 as protection before 1b?
15. **Warm-up sets.** None appear in the files. Ignore them, or allow them as notes?

**Before the epic 1b draft:**

16. **Write path.** *Resolved: the Lambda with the full guardrail.*
17. **Identity under `AWS_IAM`.** Answered by the M6 spike. Fallback: ID token in a header.
18. **Allowlist mechanism.** Role mapping by Cognito group (preferred) or a pre-sign-up trigger?
19. **Signing.** Rust `aws-sigv4` through UniFFI, hand-written Swift with CryptoKit, or the AWS SDK for Swift? What refresh-token lifetime? Is Cognito's web sign-in sheet acceptable?
20. **Distribution.** TestFlight only, or the App Store, and in which epic? This decides account deletion, Apple token revocation and the privacy policy.

### Points where reviewers disagree (author decides)

* **How far to cut epic 1.** *Resolved by the author: group A first, with LiftVault (L1) and PDF (L2) as later milestones.* This is close to zoom-out's position.
* **Parser structure (Q3).**
  * Zoom-out, design and implementation-readiness: 4-6 built-in recognizers, no profiles.
  * Inventive-catalyst: one generic parser that splits tables at header rows, with no layout-specific code. A column holding at least 70% prescriptions is treated as the prescription column. The gate is that all 11 fixtures pass with no layout code. With group A first, this approach would only pay off in L1 and L2.
* **Paste or canonical import (Q4).**
  * Design: required paste import.
  * Implementation-readiness: canonical program JSON from Files.
  * Zoom-out: neither in epic 1.
* **Upload cursor (Q5).**
  * Zoom-out, design and structural: no outbox; add a `synced_at` column or a sequence number later.
  * Implementation-readiness: if restore is in 1b, keep a cursor for every event from M3 on.
* **Epic 1b guardrail.** *Resolved by the author: keep the full guardrail.* Codebase-details' point still stands: reserved concurrency limits parallel runs, not request count, and may need a quota increase.
* **Forward-compatibility priority.**
  * Implementation-readiness and codebase-details: design the unknown-variant handling now.
  * Inventive-catalyst: a minor point for epic 1, since it only matters for 1b restore or TestFlight downgrades.
