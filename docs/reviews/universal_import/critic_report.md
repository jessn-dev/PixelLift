# Stage 7: Critic Review report

*   **Target:** `docs/Universal Import/universal_import_prd.md`, FeatureRange lines 1-695.
*   **Reviewers:**
    *   `egm-design` and `egm-structural`, against `feature-spec-standard.md`
    *   `egm-style`
*   **Background given:** the Epic 1 design and the importer RFC.

**Totals:** 6 Blocker, 31 Major, 29 Nit. Design and Structural independently found the same two Blockers: no Alternatives section, and no Risks section. Duplicates are merged in `consolidated_review_report.md`.

## Part A: Design findings (4 Blocker, 12 Major, 4 Nit)

Reviewer: `egm-design`, against `feature-spec-standard.md`. It read the Epic 1 design (lines 1-769 in full, the rest by search) and the whole RFC.

**Verdict: not ready.**
*   There's no Alternatives section and no Risks section.
*   It never says how "layout-agnostic interpretation" works.
*   It conflicts with the shipped Epic 1 design in several places, without saying it's changing those decisions.

### D1. Blocker. No Alternatives Considered section

*   **Where:** the whole document. The single path is stated in section 9 (lines 283-345) and section 12 (lines 396-398).
*   **Problem:** one design is proposed ("one universal pipeline, layout-agnostic"), and none is weighed or rejected. Epic 1 already weighed several alternatives, and this PRD quietly reopens them:
    *   E: parsing with an LLM
    *   F, G and H: recognizer strategies
    *   I: role and structure edits on the review screen
    *   J: template profiles per coach
    *   K: paste import, or canonical JSON
*   **Direction:** add an Alternatives section that weighs "universal" against at least:
    *   **(a)** a growing set of deterministic recognizers, one per layout family (the current direction)
    *   **(b)** a generic header-table recognizer plus column roles the user confirms
    *   **(c)** an LLM, on the device or hosted, as the interpreter
    *   **(d)** a canonical import format, or pasted text, as the escape hatch
    *   **(e)** template profiles

    Give each concrete trade-offs: determinism and testability, cost, device requirements, effort for a solo developer.

### D2. Blocker. No Risks and Limits section

*   **Where:** the whole document. The nearest content is section 13 (lines 642-676): one OCR example, not a risk analysis.
*   **Problem:** no failure modes, security implications, scalability limits or mitigations are named. It adds new attack surface and leaves it unaddressed:
    *   parsing untrusted legacy `.xls` files (OLE/BIFF)
    *   parsing PDFs
    *   running OCR on untrusted images
    *   fetching arbitrary website URLs and parsing their HTML
    *   keeping original files long term

    It also sets no limits on file size, page count, memory or latency for OCR on the device across multi-page scans. The shipped design caps files at 25 MB and checks for zip bombs.
*   **Direction:** add a Risks section covering:
    *   hardening against untrusted input, per format: size and page caps, decompression caps, fuzzing
    *   the cost of OCR on the device: time per page, memory, support for older devices
    *   fetching URLs: where it runs, timeouts, redirects, content size, login walls, copyright and terms of service
    *   privacy of stored source files
    *   accuracy regressions across a growing set of files
    *   how wrong imports get diagnosed. The shipped design relies on a diagnostics export the user consents to, which the PRD never mentions.

### D3. Blocker. How interpretation works is unspecified, and may silently reverse the "no LLM" decision

*   **Where:** section 2 (line 39), section 6 (lines 167-193), layer 3 (lines 308-322), Appendix Step 7 (lines 591-595).
*   **Problem:**
    *   It asserts capabilities, but names no technique.
    *   Interpreting arbitrary layouts, prose progression rules and multi-page PDF structure is exactly what the RFC's file audit judged infeasible for one guesser (RFC finding 1: "There are 7 layouts in scope, so a single generic guesser would fail.").
    *   The shipped design is deterministic Rust with a `winnow` grammar. "No LLM of any kind" was the author's decision, because output that isn't deterministic makes "no row silently dropped" impossible to prove with tests.
    *   Turning "Increase weight when all prescribed reps are achieved" into a structured rule (line 595) needs natural-language understanding, which no listed grammar covers.
*   **Why it matters:** this one choice drives cost, the minimum device, testability, offline behavior, and the whole architecture of layers 2 and 3. Without it, the PRD can't be broken into work.
*   **Direction:**
    *   State the interpretation strategy.
    *   If it stays deterministic, bound "layout-agnostic": which layout families, which notations, and which escape hatch covers the rest.
    *   If an LLM comes in, say so, mark it as reversing Epic 1 Alternative E, and handle determinism, the on-device model's limits (iPhone 15 Pro or later, about 4K tokens of context per the RFC), hosted cost, and offline behavior.

### D4. Blocker. It assumes systems and a data model that don't exist, or that differ from what shipped

*   **Where:** requirements 13 and 14 (lines 363-364), the section 8 schema (lines 237-262), layer 6 (lines 334-345), success criterion 9 (line 692).
*   **Problem:**
    *   Requirement 14 requires imported programs to "work with PixelGrind's existing logging, progression, history, and PR systems", but Epic 1 lists "Progression suggestions, PR detection" as non-goals (Epic 1 design, lines 116 and 1120). There's no progression or PR system to integrate with.
    *   The section 8 schema conflicts with the shipped counted-group model (`Program/WeekTemplate/Day/Block/Slot/SetGroup`, `Count`, `Target`, `Qty`):
        *   integer `sets`
        *   a prescribed `weight`, which the shipped model removed on purpose, with no unit
        *   `reps {min,max}` instead of `Target::Reps(Qty)`
*   **Why it matters:** requirement 13 makes a single canonical model a hard requirement, but doesn't say whether that's the shipped model, an extension of it, or a replacement. Epic 1's G5 froze the shapes of the `SetLogged` event and `prescription_snapshot` for the Epic 1b upload, so a schema change without a plan means exactly the data migration G5 exists to prevent.
*   **Direction:**
    *   Name the shipped program model as canonical, with a table mapping the extensions needed: weeks, phases, deload, progression rules, percentage loading, tempo, RPE.
    *   Restate requirement 14 as "new" progression and PR capabilities with their own scope, or move it out.
    *   Add a compatibility note on how the program document's `schema_version` upgrades, and on event immutability.

### D5. Major. No Goals and Non-Goals, and the format phasing contradicts itself

*   **Where:** the section 3 table (lines 79-89), requirement 3 (line 353), section 5 PDF (lines 146-147), layer 1 (lines 289-295), section 11 (lines 373-377).
*   **Problem:**
    *   Scanned PDFs and OCR are "supported" (sections 3 and 5), but OCR is an Epic 1 non-goal.
    *   Images and URLs are "later phases" (line 89), yet part of layer 1, and URLs reappear under section 11, "Future".
    *   `.xls` appears only in the section 3 table.
    *   Nothing is declared out of scope: Numbers, Google Sheets links, transposed or formula-driven layouts (like RFC group E), handwriting, files with several programs.
*   **Why it matters:** the standard requires goals and non-goals. For a solo developer, an unbounded "any format, any source" scope is the biggest delivery risk, and the RFC itself cut scope for that reason (Alternative L).
*   **Direction:** add explicit goals and non-goals, with a phase table (format × layout family × notation) tied to the existing L1 (LiftVault `.xlsx`) and L2 (text-layer PDF) milestones.

### D6. Major. The success criteria can't be measured

*   **Where:** section 14 (lines 680-695); section 10 requirements 1, 5 and 6 (lines 351-356).
*   **Problem:** "correctly identifies", "extracted accurately", "recognize different workout structures" and "a trainer who has never heard of PixelGrind" come with no accuracy bar, test files, hold-out file or edit budget. The shipped design set concrete bars:
    *   no rows silently dropped
    *   at least 95% of fields correct, with V6 held out as an unseen test
    *   at most 5 review edits per file
    *   100% on the personal `.xlsx`
*   **Why it matters:** "universal" can never be declared done, and regressions across layouts go unseen.
*   **Direction:** define test files per format and layout family, bars for accuracy and silent drops, a hold-out policy, and a review-edit budget. Reuse the existing `insta` snapshot approach.

### D7. Major. Review editing reopens a rejected decision

*   **Where:** section 7 (lines 218-225).
*   **Problem:** the PRD lets users "assign exercises to the correct workout day" and "correct incorrectly interpreted information". Epic 1 rejected structural and role edits (Alternative I): a wrong guess is a parser bug, reported through the diagnostics export. With truly arbitrary layouts, misreading the structure (the wrong column or day) becomes the main failure, and editing row text can't fix it.
*   **Why it matters:** either the review screen grows into a structure editor (which the RFC warned becomes a program editor), or users with new layouts are stuck until the next build.
*   **Direction:** decide explicitly. Either add structural editing (column roles, reassigning days) and accept the scope, or keep the current rule and define the fallback for unknown layouts.

### D8. Major. The weekday schedule contradicts the shipped rotation

*   **Where:** Appendix Step 4 (lines 531-540) and Step 6 (lines 565-569: "On Monday... Today's Workout").
*   **Problem:** the example assigns workouts to weekdays and drives "Today's Workout" from the calendar. The shipped rotation never uses the weekday (Epic 1 design, line 425); planned weekdays are read only by the habit layer.
*   **Why it matters:** it changes core logging behavior without saying so, and raises questions it doesn't answer: what's "today" when the lifter misses Monday, and how does that interact with skipping and picking a day?
*   **Direction:** keep the next-in-order rotation and phrase the example that way, or propose calendar scheduling as a deliberate change, with the missed-day behavior spelled out.

### D9. Major. Templates, weeks and the program's end aren't modeled

*   **Where:** Appendix Step 3 (lines 488-490) and Step 5 (lines 550-553).
*   **Problem:** "twelve program weeks, four scheduled workout instances per week", with none of these defined:
    *   how scheduled instances are stored
    *   what happens after week 12 (end, repeat, or prompt)
    *   how phases and deload weeks pick templates
    *   how A/B alternation at 4 days a week is represented

    The shipped model uses `WeekTemplate.applies_to` with an open range and a cycle counter.
*   **Why it matters:** program duration, phases and deload (the section 2 table, lines 58-59) need model support, and the illustrative schema can't express them.
*   **Direction:** map duration, phases and deload onto `WeekTemplate` ranges, or propose a model extension, and define what happens at the end of the program.

### D10. Major. The examples make up values, against the PRD's own "ask, don't invent" rule

*   **Where:** section 6 (line 193), requirement 10 (line 360), Appendix Step 6 (line 581, 135 lb) and Step 7 (line 595).
*   **Problem:**
    *   The source sheet has no weights, yet the workout shows 135 lb pre-filled.
    *   The vague rule "increase weight when all prescribed reps are achieved" is quietly read as "top of the range across all working sets".
    *   The example does exactly what requirement 10 forbids.
*   **Why it matters:** examples become the de facto spec, and implementers will copy the invention.
*   **Direction:**
    *   Show the weight empty, or as the lifter's own last value, clearly labelled.
    *   Keep the progression rule as raw text, or have the user confirm it during review.
    *   State where pre-filled values come from: the program, the lifter's history, or a suggestion.

### D11. Major. Ambiguity detection isn't defined

*   **Where:** section 6 (line 193), section 7 (line 227), section 13 (lines 657-661).
*   **Problem:** `4 × 68` parses as a valid prescription, so a grammar won't flag it. Nothing says how "cannot confidently interpret" is computed: a confidence per field, OCR confidence scores, plausibility bounds (reps over 30, sets over 10), or cross-checks against other weeks.
*   **Why it matters:** requirement 12 and the section 13 promise can't be tested without defined triggers, and OCR digit-merge errors are a known, common failure.
*   **Direction:** list the confidence signals and thresholds per source type (parse failure, plausibility bounds, OCR confidence, inconsistency), and map each to the existing understood / unsure / could-not-read states.

### D12. Major. It overstates what the parsers can recognize

*   **Where:** section 2 (line 36, custom formatting and merged cells), section 5 Excel (lines 129-138), section 5 PDF (lines 146-149).
*   **Problem:** the RFC flagged these limits, and the PRD assumes them away:
    *   `calamine`'s merged-cell API works only for `.xlsx`, and covered ODS cells come back empty.
    *   Neither format exposes colors or fonts, so meaning carried by bold headings or colored superset groups can't be read.
    *   PDFKit has no word-level API, and selecting by line scrambled group H.
    *   Splitting columns by the x-positions of headers (groups F, G) "has not been shown yet".
    *   Tables that span pages, and table OCR on the device, are unproven.
*   **Why it matters:** with the chosen libraries, some of these requirements may be impossible.
*   **Direction:** for each claimed capability, name the library or API and its evidence status (verified, to verify, infeasible), and mark the unverified ones as spikes.

### D13. Major. Keeping the original file conflicts with the shipped cleanup decision, and adds storage and privacy costs

*   **Where:** section 8 (line 281), requirement 11 (line 361), Appendix line 559.
*   **Problem:** the shipped design deletes the cached file on Save, and keeps only the cell text plus the SHA-256 (Epic 1 design, line 460). The PRD never weighs the costs of keeping originals:
    *   **storage:** files up to 25 MB (group H is 11 MB), and every version is kept
    *   **backup:** the size of the iCloud device backup
    *   **Epic 1b:** uploading source files is an RFC non-goal
    *   **privacy:** real sheets hold nutrition plans, body weight and body-fat data (Epic 1 design, line 1115), plus third-party copyrighted content
*   **Direction:** decide keep vs. discard as an explicit alternative. If kept: a size cap, a location (in or out of backups), a delete action, and whether originals are ever uploaded.

### D14. Major. Importing from a website URL needs a network and is security-sensitive, and has no design

*   **Where:** section 3 (line 87), layer 1 (line 295), section 11 (lines 375, 382).
*   **Problem:** it doesn't say:
    *   whether fetching happens on the device or a server (server-side parsing is an RFC non-goal)
    *   how JavaScript-rendered pages, redirects, response size and timeouts are handled
    *   how site navigation noise is stripped (seen in group F)
    *   what the legal and terms-of-service position is on scraping paywalled content

    "Handle paywalled content gracefully" isn't a design.
*   **Why it matters:** it's the only feature that breaks the "the phone is the whole product, offline" principle, and it brings in a new class of untrusted input.
*   **Direction:** move URL import out of scope with a reason, or give it its own section: where it fetches, limits, how content is extracted, and the legal position.

### D15. Major. History and record tracking assume an exercise identity that doesn't exist

*   **Where:** Appendix Step 8 (lines 623-636), success criterion 9 (line 692).
*   **Problem:** the imported exercise is "Barbell Bench Press", but history and records show "Bench Press". The shipped design keeps raw names, with no matching or aliases (Alternative N, deferred). Across different trainers, the same lift will have different names, so identifying records and comparing workouts split apart.
*   **Direction:** scope history and records to exact raw-name matches, or add exercise identity and aliases as a stated dependency, with its own risks (typos like `Roamnian Deadlift`).

### D16. Major. The required fields contradict real notation

*   **Where:** the Expected Data Fields table (lines 43-59).
*   **Problem:**
    *   "Number of sets" and "Repetitions" are Required, but the audited files contain open counts (`40 total`), set ranges, time targets (`Planks 60 sec`), distance targets (`400 Meters`), `Failure`, and timed AMRAP.
    *   The shipped model represents these with `Count::Open/Range` and `Target::Seconds/Distance/Failure`.
    *   "Program name" and "Workout day/order" are Required, yet the appendix infers them or asks for them during review.
*   **Why it matters:** strict validation would reject or force-fit valid programs, which is the "flattening" the original problem statement criticized.
*   **Direction:** define "required" as "required to save, possibly supplied during review". Replace sets and reps with "a target of some kind", or an explicit raw/unparsed fallback.

### D17. Nit. The product name and heading numbers are inconsistent

*   **Where:** lines 1-5, and the headings at lines 404, 642 and 680.
*   **Problem:** the header says PixelLift while the body says PixelGrind, and the appendix headings "5", "13" and "14" collide with the body's section 5 and continue past section 12.
*   **Direction:** rename consistently, and renumber the appendix A.1-A.3.

### D18. Nit. The problem statement has no evidence and no real users

*   **Where:** section 1 (lines 13-25).
*   **Problem:** it's framed around trainers sharing programs with clients, but the author no longer has a coach and imports a personal `.xlsx` (Epic 1 design, lines 16 and 874), and the app is distributed through TestFlight only.
*   **Direction:** state the actual users and the evidence (which files, which sources), and scope "universal" to that.

### D19. Nit. The Share Sheet entry point is ambiguous

*   **Where:** section 4A (lines 101-104).
*   **Problem:** a Share Extension or "Open in"? A Share Extension runs in a memory-limited separate process, and shouldn't run OCR or parsing. The shipped design copies the file to `Caches/ImportInbox` and parses it in the app.
*   **Direction:** state "Open in, copy to the inbox, parse in the app".

### D20. Nit. Re-importing and versions aren't covered

*   **Where:** sections 4 and 7.
*   **Problem:** it says nothing about a trainer sending an updated program, importing the same file twice (the same SHA-256), or abandoned reviews. The shipped design has a version-switch sheet, and drafts.
*   **Direction:** reference the existing flows, or state what changes.

## Part B: Structural findings (2 Blocker, 9 Major, 6 Nit)

Reviewer: `egm-structural`, against `feature-spec-standard.md`. **Verdict: does not pass.**

### S1. Blocker. No Alternatives Considered section

*   **Where:** the whole document. The only trace is one sentence in section 12 (line 398): "Rather than developing separate, incompatible PDF and Excel import systems…".
*   **Problem:** no section weighs rejected designs, or gives reasons for rejecting them.
*   **Why it matters:**
    *   The standard's Alternatives Rule fails a spec that offers one path without documented rejected options.
    *   The biggest choice, how interpretation works (rules and heuristics, on-device ML, a hosted LLM, server OCR), is never stated or compared.
    *   Epic 1 already rejected parsing with an LLM (Alternative E), and a new reader can't tell whether this PRD reopens that.
*   **Direction:** add an "Alternatives Considered" section, with concrete trade-offs (cost, privacy, offline use, accuracy, effort) for at least:
    *   the interpretation approach
    *   separate importers per format vs. one pipeline (move the line 398 sentence here)
    *   template profiles vs. layout-agnostic import
    *   OCR and URL fetching on the device vs. on a server

### S2. Blocker. No Risks & Mitigations section

*   **Where:** the whole document. Risks are scattered: paywall handling for websites at line 382, and the OCR misread only in the appendix (lines 657-676).
*   **Problem:** there's no section on failure modes, security, limits or mitigations. Unaddressed:
    *   hostile files: a zip-bomb `.xlsx`, malformed PDFs, the attack surface of a legacy `.xls` parser
    *   server-side request forgery and privacy when fetching website URLs
    *   whether OCR runs on the device, or sends the user's document off it
    *   limits on file size, page count and parse time
    *   misread data reaching progression and records
*   **Why it matters:** the standard requires failure modes, security implications, scalability limits and their mitigations.
*   **Direction:** add a Risks & Mitigations table (Risk / Impact / Mitigation / phase). Move the section 13 OCR case there, or link to it.

### S3. Major. The heading levels are inverted, and there are many H1s

*   **Where:** line 5 (H1 title), line 7 (H2 subtitle), lines 13-384 (each numbered section is an H1), line 402 (the appendix H1).
*   **Problem:** an H2 sits above a run of H1s, so the outline is upside down. With 14 H1s, the title isn't the document's root.
*   **Why it matters:** generated tables of contents and outline tools nest wrongly, and a reader can't see the document's shape.
*   **Direction:**
    *   Keep one H1, the title, and make line 7 plain text.
    *   Demote sections 1-12 and the appendix to H2, and their children to H3 and H4.
    *   The current H2 subsections (lines 41, 77, 95, 109, 127, 142, 287-334) become H3.

### S4. Major. The product name contradicts the provenance comment

*   **Where:** lines 1-3 vs line 5, line 9 and every line of the body.
*   **Problem:** the comment says "the product is now named PixelLift" and "Text unchanged", but the title and body say "PixelGrind" throughout, while related designs say "PixelLift R1".
*   **Why it matters:** a new reader can't tell whether these are the same product, and searching across documents breaks.
*   **Direction:** use one name everywhere, including the title, or add a note under the title: "PixelGrind = former name of PixelLift".

### S5. Major. Section numbers collide between the body and the appendix

*   **Where:** line 123 ("# 5. Document Interpretation") vs line 404 ("## 5. Realistic End-to-End Example"); also lines 642 ("## 13.") and 680 ("## 14.").
*   **Problem:** there are two section 5s, and sections 13 and 14 continue the body's numbering while sitting under the appendix.
*   **Why it matters:** references such as "§5" are ambiguous, and findings can't cite sections reliably.
*   **Direction:** renumber the appendix A.1-A.3, or fold 13 and 14 into the body (S6).

### S6. Major. Normative content sits in an appendix labelled as an example

*   **Where:** section 13 (lines 642-676, handling an imperfect import) and section 14 (lines 680-695, the success criteria).
*   **Problem:**
    *   The acceptance criteria and failure-handling rules sit under "Appendix A (pasted separately): Realistic End-to-End Example".
    *   They overlap with section 10 and disagree with it. Section 10's requirement 11 (keep the original file) has no counterpart in section 14, and section 14's item 8 (start logging immediately) has none in section 10.
*   **Why it matters:** readers treat appendices as non-binding, and two requirement lists that disagree have no stated precedence.
*   **Direction:**
    *   Move section 14 into the body as "Success Criteria".
    *   Give requirements IDs (R1…Rn), and map each criterion to a section 10 requirement.
    *   Keep the appendix as illustration only.

### S7. Major. No problem statement

*   **Where:** section 1, "Core Product Philosophy" (lines 13-25).
*   **Problem:** section 1 states a principle, not a problem. It gives no current state (Epic 1 accepts only specific layouts), no evidence of pain, and no "why now".
*   **Why it matters:** the standard requires a problem statement, and without one, scope and success can't be judged.
*   **Direction:** add a "Problem Statement" section before section 1 covering:
    *   what Epic 1 import supports today
    *   which files fail, citing the file audit in `workout_program_importer.md`
    *   the effect on users

### S8. Major. No Goals and Non-Goals, and the phase scope contradicts itself

*   **Where:** line 89, section 9 layer 1 (lines 289-295), section 10 requirement 3 (line 353), section 11 (lines 373-375).
*   **Problem:**
    *   Line 89 puts images and websites "in later development phases".
    *   Layer 1 lists them as inputs.
    *   Section 10 requires only PDF and Excel.
    *   Section 11 lists URLs and screenshots as future work.
    *   CSV, `.xls` and scanned PDFs have no stated phase.
*   **Why it matters:** the standard requires goals and non-goals, and a reader can't tell what the first release ships.
*   **Direction:** add a "Goals and Non-Goals" section with a phase table (format / phase / in scope). Fold section 11 into non-goals or future work, and make layer 1 match.

### S9. Major. The architecture has no data flow and no link to the existing system

*   **Where:** section 9 (lines 283-345).
*   **Problem:** the six layers are only bullet lists. Missing:
    *   the interfaces and data passed between layers
    *   where each layer runs: Rust core or Swift, on the device or over the network
    *   how layer 5's corrections loop back into layer 4's validation
    *   how it relates to the existing Epic 1 import pipeline and the SwiftData event storage. Requirement 14 (line 364) says "existing ... systems", but names none.
*   **Why it matters:** the standard requires a component layout, data flows and integration with the existing system. A new engineer can't tell whether this replaces or extends the Epic 1 pipeline.
*   **Direction:**
    *   Add a data-flow diagram, or a numbered flow.
    *   Add a component table: layer / runs in / input / output / existing component reused or replaced.
    *   Link the Epic 1 design sections ("Rust core: the import pipeline", "Program model"). The document currently has no links at all.

### S10. Major. A core model concept is defined only inside an example

*   **Where:** Appendix Step 3 (lines 488-490) and Step 5 (lines 550-553) vs section 8 (lines 231-281).
*   **Problem:**
    *   "Reusable workout templates vs scheduled workout instances" first appears in the appendix.
    *   Neither the section 8 schema nor the list at lines 264-279 mentions templates, instances or the weekly schedule.
    *   The "Expected Data Fields" table (lines 43-59) also omits the schedule.
*   **Why it matters:** a reader of the body would model 48 workout rows, which is exactly what line 490 warns against.
*   **Direction:** add templates, instances and the schedule to section 8, and add a short Terms section near the top.

### S11. Major. What requirements mean is undefined

*   **Where:** the "Expected Data Fields" table (lines 43-59), section 10 (lines 351-365), and "should" and "must" throughout.
*   **Problem:**
    *   The "Required" column doesn't say whether a field must be in the source file or must exist after review. "Workout day/order" is Required, yet the appendix (lines 531-533) imports a file without it by asking the user.
    *   Section 10 mixes "must" and "should": requirement 11 is "should", and every other item is "must".
    *   Sections 1-9 say "should" for things section 10 makes "must".
    *   There are no requirement IDs.
*   **Why it matters:** layer 4 "validates required fields" (line 328), so the definition decides whether an import is blocked.
*   **Direction:**
    *   Define the column, for example: "Required in canonical model; may be supplied during review".
    *   State a MUST/SHOULD keyword rule.
    *   Give section 10's items stable IDs.

### S12. Nit. No document metadata

*   **Where:** lines 1-3, an HTML comment only.
*   **Direction:** add status, owner, date, version and reviewers in a front-matter block.

### S13. Nit. No Open Questions section

*   **Problem:** open items exist: "ask the user" (line 193) has no defined UI, and there's no rule for detecting lb or kg.
*   **Direction:** add an "Open Questions" section.

### S14. Nit. Horizontal rules are used inconsistently

*   **Where:** lines 11, 400, 640 and 678, but none between sections 1-12.
*   **Direction:** use them everywhere or nowhere.

### S15. Nit. Bold text used as headings

*   **Where:** lines 201, 428, 438, 449, 496, 510, 521, 569, 577, 648, 665.
*   **Problem:** these are acceptable as mock-UI captions, but can be mistaken for headings.
*   **Direction:** mark them consistently, for example as "Mock:" captions.

### S16. Nit. The main journeys are labelled "Example:"

*   **Where:** section 4 A and B (lines 97, 111).
*   **Direction:** rename them "User journey", or CUJs, to match the Epic 1 design.

### S17. Nit. Wording doesn't match between sections

*   **Problem:**
    *   "4 days per week" (line 434) vs "4 days/week" (line 504).
    *   "Rep Target" (line 440) vs "Reps" (line 512).
    *   "Programs → Import Program → Select File" (line 467) vs "Chooses a document from the iOS Files application" (line 116).
    *   The appendix heading carries provenance text, "(pasted separately)" (line 402).
*   **Direction:** align the wording, and move the provenance text into the comment.

**Formatting checks passed:** table borders and separators, a fenced and tagged JSON block (lines 237-260), and the inline code at line 657.

## Part C: Style findings (0 Blocker, 10 Major, 19 Nit)

Reviewer: `egm-style`. It read the whole range and both background designs. Most of the Majors share one cause: requirements written as absolutes or vague adjectives, with no testable bar.

### Y1. Major. The product name

*   **Where:** the header comment (line 3), the title, and every reference in the body (lines 5, 9, 15 … 695).
*   **Problem:** the comment says PixelLift, while the body says "PixelGrind" more than 60 times. A new reader can't tell whether these are two products, which breaks the one-term-per-thing rule.
*   **Rewrite:** replace "PixelGrind" with "PixelLift" everywhere. If the pasted text must stay verbatim, add a line under the title: "PixelGrind in this document means PixelLift (renamed 2026-11-28)."

### Y2. Major. Systems claimed to exist that aren't built

*   **Where:** section 10 item 14 (line 364), Appendix Step 7 (lines 595-615) and Step 8 (lines 630-636), section 14 item 9 (line 692).
*   **Problem:**
    *   Item 14 says "PixelGrind's existing logging, progression, history, and PR systems".
    *   The background designs list progression suggestions and PR detection as non-goals (`epic1_import_and_offline_logging.md:116`, `workout_program_importer.md:444`).
    *   So "existing" and "work normally" describe systems that aren't built, and Steps 7-8 present weight suggestions and PR detection as current behavior.
*   **Rewrite:**
    *   Item 14: "Imported programs must work with PixelLift's logging and history. Progression suggestions and PR detection are planned (see <epic>). When they ship, they must read imported programs without import-specific code."
    *   Mark Steps 7-8: "(Planned: requires the progression epic.)"

### Y3. Major. "Should" and "must" are used loosely

*   **Where:** the whole document; clearest in section 10 (lines 349-365).
*   **Problem:**
    *   Sections 1-9 state requirements with "should" (for example lines 15, 29, 140, 233, 281).
    *   Section 10's lead-in, "should guide implementation", introduces a list of "must" items, and item 11 (line 361) switches back to "should".
    *   For example, the original file "should remain available" (line 281), and line 361 says "should" again, so it's unclear what's binding.
*   **Rewrite:**
    *   Define the terms once under Purpose: "MUST = required for release. SHOULD = expected unless a documented reason exists. MAY = optional."
    *   Apply them consistently, and change line 349 to "Release requires all MUST items below."

### Y4. Major. Absolute layout claims that can't be measured

*   **Where:** line 25 ("should never be a prerequisite"), line 39 ("regardless of its location or presentation"), line 351 ("must be spreadsheet-layout agnostic"), line 355 ("must recognize different workout structures"), line 695 ("The ultimate test").
*   **Problem:** none of these can be checked. The background design states that 7 layouts are in scope, and that a single generic guesser would fail (`workout_program_importer.md:114`).
*   **Rewrite:**
    *   Line 351: "PixelLift MUST import every layout in the fixture set (<list or link>) without the user editing the file. For any other layout, PixelLift MUST either import it, or name the unrecognised part and offer <fallback>."
    *   Delete line 25; line 15 already states the idea.

### Y5. Major. The format table mixes current and deferred scope

*   **Where:** section 3, the "Supported Import Formats" table (lines 77-89); section 5 PDF, "Scanned PDFs" (line 147); section 10 item 3 (line 353).
*   **Problem:**
    *   The table is titled "Supported", but lists OCR, images and URLs. Line 89 then calls images and websites "later phases", and says nothing about scanned PDFs.
    *   Item 3's "must support PDF and Excel" names neither the PDF type (text or scanned) nor the Excel format (`.xlsx` or `.xls`).
    *   The existing design defers scanned PDFs and OCR (`workout_program_importer.md:431`).
*   **Rewrite:**
    *   Add a "Phase" column (for example `.xlsx` = L1, text PDF = L2, scanned PDF, images and URLs = later), and retitle the table "Import Formats by Phase".
    *   Item 3: "MUST import .xlsx and text-layer PDF. Scanned PDF, images and URLs are later phases."

### Y6. Major. A hedge and an absolute disagree

*   **Where:** line 61 ("preserve additional programming information whenever possible") vs line 362 ("Importing must not silently discard information").
*   **Problem:** "whenever possible" is an uncalibrated hedge, and it contradicts the absolute in item 12.
*   **Rewrite:** line 61: "Text that PixelLift cannot map to a schema field MUST be kept as raw text on the nearest exercise or workout, and shown in review."

### Y7. Major. Human mental verbs used as requirements

*   **Where:** line 163 ("should understand that these pages belong to one program"), line 169 ("must understand what the trainer intended"), line 193 ("cannot confidently interpret").
*   **Problem:** "understand", "intended" and "confidently" can't be tested, and line 193 has no confidence threshold.
*   **Rewrite:**
    *   Line 169: "PixelLift MUST map each prescription to a typed field (fixed reps, rep range, AMRAP, RPE, percentage, tempo, rest, progression, deload)."
    *   Line 193: "If a value fails parsing or a plausibility check (<rule>), PixelLift MUST mark it 'Needs confirmation' and must not fill in a value."

### Y8. Major. The example invents a rule the PRD forbids

*   **Where:** Appendix Step 7 (line 595).
*   **Problem:** on a range of 8-10, "all prescribed reps" could mean 8 or 10. The app silently picks the top, while section 6 (line 193) and item 10 (line 360) require asking.
*   **Rewrite:** "The rep target is a range, so PixelLift asks during review whether 'all prescribed reps' means the bottom (8) or the top (10) of the range. The user picks the top."

### Y9. Major. The OCR failure example never says how the error is caught

*   **Where:** section 13 (lines 657-661).
*   **Problem:** "4 × 68" is implausible rather than ambiguous, and nothing says what detects it. It's the document's only failure example, so without a mechanism, "flag the ambiguous prescription" is an uncalibrated claim.
*   **Rewrite:** "PixelLift flags the squat row because <OCR character confidence is below X / 68 reps exceeds the plausibility limit of Y for a set>. It does not import 68 reps."

### Y10. Major. Success criteria with no bar

*   **Where:** section 14 items 2-4 (lines 685-687): "correctly identifies", "extracted accurately", "represented correctly".
*   **Problem:** these can't be tested. The background design says a goal can't be called done without a number (`workout_program_importer.md:219`).
*   **Rewrite:** "On the fixture set, at least N% of prescriptions parse to the expected value with no user edit. Every remaining one is flagged in review, and none is wrong without a flag."

### Y11. Nit. Appendix numbering

*   **Where:** the header comment (lines 1-3) and the appendix headings (lines 404, 642, 680).
*   **Problem:** "5" collides with the main section 5, and "13" and "14" read as part of the body.
*   **Rewrite:** renumber them A.1-A.3.

### Y12. Nit. A long Purpose sentence

*   **Where:** line 9.
*   **Problem:** one 37-word sentence.
*   **Rewrite:** "Purpose: define how PixelLift imports workout programs from any source and format. No template is required."

### Y13. Nit. Filler in section 1

*   **Where:** line 13 ("Core Product Philosophy") and line 19 ("The fundamental principle is:").
*   **Rewrite:** retitle section 1 "Principles", and delete line 19, keeping the bold line 21.

### Y14. Nit. A wordy sentence

*   **Where:** line 23, "PixelGrind's responsibility is to interpret".
*   **Rewrite:** "PixelLift interprets the program, extracts its data and converts it to the internal schema."

### Y15. Nit. Section 12 repeats sections 1 and 9, with marketing copy

*   **Where:** section 12 (lines 384-398), including "works seamlessly" (line 390) and the slogan "PixelGrind makes them work" (lines 392-396).
*   **Rewrite:** delete section 12, or cut it to "Formats share one import pipeline and one output schema." Drop "seamlessly" and the slogan.

### Y16. Nit. The list of sources overlaps

*   **Where:** lines 67-75: "downloaded from fitness websites", "Purchased" and "Online training programs".
*   **Rewrite:** "Programs from trainers, websites (free or paid), other apps, friends, or the user's own spreadsheets."

### Y17. Nit. "Reliable" is unqualified

*   **Where:** line 89, "primary reliable import paths".
*   **Rewrite:** "Downloaded PDF and spreadsheet files are the first-phase import paths."

### Y18. Nit. "Primary" and "underlying"

*   **Where:** line 93 ("two primary entry points") and line 121 ("same underlying import engine").
*   **Problem:** "primary" implies other entry points exist, and "underlying" adds nothing.
*   **Rewrite:** "two entry points" and "the same import engine".

### Y19. Nit. The flows are labelled "Example:"

*   **Where:** lines 97 and 111.
*   **Problem:** these lists are the flows themselves, not examples.
*   **Rewrite:** delete "Example:".

### Y20. Nit. Inconsistent UI labels

*   **Where:** lines 115-116 ("Selects Import Program", "Chooses a document from the iOS Files application") vs line 467 ("Programs → Import Program → Select File").
*   **Rewrite:** pick one set of labels, and use it in both places.

### Y21. Nit. Passive voice

*   **Where:** line 197, "users should be presented with a preview".
*   **Rewrite:** "Before saving, PixelLift shows a preview."

### Y22. Nit. "Clearly"

*   **Where:** line 227, "clearly distinguish".
*   **Rewrite:** "The preview marks each field as Extracted, Missing, or Needs confirmation."

### Y23. Nit. Weight without a unit

*   **Where:** line 252, `"weight": 135`.
*   **Problem:** no unit, while `rest_seconds` names its unit.
*   **Rewrite:** `"weight_lb": 135`, or add a `"unit"` field.

### Y24. Nit. "Eventually"

*   **Where:** line 264, "should eventually accommodate".
*   **Problem:** it gives no phase.
*   **Rewrite:** "Later schema versions MUST add:", naming the phase where known.

### Y25. Nit. Filler in headings

*   **Where:** line 283 ("Recommended Architecture"), line 285 ("universal import pipeline"), line 347 ("Important Product Requirements").
*   **Rewrite:** "9. Architecture", "one import pipeline", "10. Product Requirements".

### Y26. Nit. "Gracefully"

*   **Where:** line 382, "handle ... gracefully".
*   **Problem:** it can't be measured.
*   **Rewrite:** "If a URL needs a login or returns no program, PixelLift shows <message> and offers file import."

### Y27. Nit. Filler and rhetorical phrasing in the appendix

*   **Where and rewrite:**

| Line | Current | Rewrite |
| :--- | :--- | :--- |
| 402 | "Realistic End-to-End Example" | "End-to-End Example" |
| 410 | "designed specifically" | "not designed for PixelLift" |
| 459-461 | "That should not matter." | delete line 461 |
| 642 | a question as heading | "13. Handling Misread Values" |
| 676 | "This is an important distinction:" | delete the lead-in |
| 695 | "The ultimate test", "never heard of PixelGrind" | "Acceptance test: a user imports a program by a trainer with no PixelLift knowledge and starts training without rebuilding it." |

### Y28. Nit. "Multiple" where the count is known

*   **Where:** line 480 ("Two workout templates") and line 481 ("Multiple exercises").
*   **Rewrite:** "11 exercises".

### Y29. Nit. Inconsistent names and an unexplained value in the appendix

*   **Problem:**
    *   "Workout A – Upper Body" (line 510) vs "Upper Body – Workout A" (line 569).
    *   "Bench Press" vs "Barbell Bench Press" (lines 625-628).
    *   Line 581 shows 135 lb, but the source sheet (lines 440-447) has no weight column, so the value's origin is unexplained.
*   **Rewrite:** use one name for each. Before the table at line 579, add: "The sheet gives no weights. The user enters 135 lb on the first set."
