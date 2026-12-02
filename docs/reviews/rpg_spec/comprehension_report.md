# Stage 6: Comprehension Test report

Target: `docs/PixelLift_RPG_Design_Specification.pdf`, read alone (no Goldfish context). Reviewer: `egm-comprehension`. FeatureRange: lines 1-302 of `spec_text.txt` (the whole document); DetailedRange: N/A.

**Orchestrator note:** lines 229-235 of `spec_text.txt` hold a Swift compiler warning from the extraction script, not document text; it is left in place so line numbers stay the same across stages 6-8.

Comprehension review (Stage 6, REVIEW mode). Target: /Users/mrbubbles/Documents/GitHubProjects/Workout/docs/PixelLift_RPG_Design_Specification.pdf. I read the full text (/Users/mrbubbles/Documents/GitHubProjects/Workout/docs/reviews/rpg_spec/spec_text.txt, lines 1-302) and page images 1, 3, 8, 9 and 12. No standard applied. All required files were readable.

Extraction note: lines 229-235 of spec_text.txt contain a Swift compiler warning from the extraction script. The real text, checked on page 9, is "JobProgress | Qualifying program weeks, job tier and eligibility evidence." This is not a defect in the document.

## What this proposes
The document adds a persistent RPG character on top of the PixelLift workout diary. The character earns XP from completed workouts and levels up on cumulative XP thresholds. It moves through job tiers (Jobless, Starter, Advanced, Master) based on "qualifying weeks" plus a minimum level, and its sprite and equipment change automatically at set milestones. The character has 100 vitality. Each missed planned workout, counted after a 24-hour grace period, costs XP and vitality. At 0 vitality the character dies permanently and moves to a Legacy record. The user then starts a new Level 0 character, and workout data is kept. A user-reported injury starts a recovery mode: covered sessions are not penalized, and approved alternative workouts and check-ins earn reduced XP. Behind this sits an event-driven, idempotent, append-only ledger engine with versioned rules. Most numbers are marked as proposals for playtesting.

## How the existing system works, per this document
PixelLift is a workout diary. Users import workout programs and log sets. It has Home (with a primary Resume Workout action), History and Programs screens. It records PRs and achievements and supports offline logging (pages 1 and 8). The document never says whether PixelLift today has a calendar-bound schedule, a backend to sync with, or an achievements system. The new mechanics depend on all three. The page 1 concept board shows Calendar, Progress, RPE and Settings screens, and the document does not say whether any of them exist yet.

## Findings

1. Severity: Blocker
Affected Scope: Section 4, Vitality (lines 88-113); line 108 "stabilization path"; line 285
The document never says how vitality goes back up. Every vitality rule it gives is a penalty. Line 108 promises a "stabilization path" for Dying characters, but none is defined. If vitality never regenerates, every character dies after about 15-20 misses spread over its whole life, however consistent the user is. That contradicts line 285: "a single disruption is recoverable." I cannot paraphrase how a character gets from Wounded back to Healthy, and that recovery is central to the permanent-death lifecycle.

2. Severity: Major
Affected Scope: lines 6, 10-11, 89-90, 117, 299 ("from the conversation", "Confirmed by the user", "as selected by the user", "The user selected alternative training")
"User" means two things in this document: the app's end user, and a stakeholder who made design decisions in a "conversation" the reader never sees. Line 89-90 ("Missed planned workouts reduce both XP and vitality, as selected by the user") reads like an end-user setting. Line 117 reads like an in-app choice between freezing the RPG and alternative training. A new reader cannot tell which decisions are product decisions and which are user options. Name the decision-maker, for example "product owner", and drop or replace the references to the conversation.

3. Severity: Major
Affected Scope: Section 4 scheduling rules (lines 96-102); line 21; line 90; line 112; line 288
The whole penalty system depends on a "planned schedule" with "scheduled days", "rest days", "planned deloads" and rescheduling. The document never says where this schedule comes from. Possible sources: imported programs, a calendar feature, or user-assigned days. A "3-day program" (line 241) does not by itself fix which days are due. The document also does not say how the app knows a deload or rest day is planned, when the 24-hour grace period starts (start or end of the scheduled day), or which time zone applies.

4. Severity: Major
Affected Scope: Section 8 (lines 206-214, 220); TrainingPlanOccurrence (line 227)
The document does not say who or what emits WorkoutMissed, or when. A miss is the absence of an event, so something must detect deadline expiry, and the app may be closed or offline. Line 220 says offline events "synchronize", but no sync target is described: no server, account backend or multi-device model. The reader has to assume this infrastructure exists.

5. Severity: Major
Affected Scope: "approved" / "appropriate" (lines 21, 53, 68-69, 121, 128, 132-133)
The document uses "Approved alternative", "approved recovery", "approved equivalent", "user-approved" and "appropriate" without defining any approval mechanism. It never says who approves, how approval is recorded, or who decides what is "appropriate". Line 133 adds "guided by an appropriate professional", which suggests a third party with no defined role in the flow. Without this, the XP rules for alternatives and reduced sessions cannot be evaluated.

6. Severity: Major
Affected Scope: "qualifying week" / "planned training objectives" / "weekly training objective" / "valid training events" / "additional qualifying workout" (lines 53, 61, 67, 71, 208)
"Planned training objectives" is undefined: it could mean sessions, sets or volume. The document does not say whether the "Weekly training objective" (+30 XP) is the same as the 75% qualifying-week threshold. "Valid" and "qualifying" workouts are never defined, so "validate event" (line 208) has no criteria. The document also does not say whether a week is a calendar week or a program week.

7. Severity: Major
Affected Scope: Section 3 XP vs. level (lines 83-85, 280)
The document says penalties "reduce current progression" but do not de-level, and that lifetime XP is "tracked separately". It does not say which number the level thresholds use: current XP, lifetime XP, or highest level reached. It also does not say what an XP penalty actually changes. If level uses lifetime XP, the penalty has no visible effect. If it uses current XP, the no-de-level rule needs an explanation. Open decision 4 (line 280) depends on the answer.

8. Severity: Major
Affected Scope: Jobs (lines 34-35, 55-57, 275); mockup page 8 ("ADVENTURER")
The document does not explain how job family (Warrior/Ranger/Adventurer) relates to job tier (Starter/Advanced/Master). The mockup shows "ADVENTURER" with no tier. "Derived from the user's program and history" (line 56) gives no derivation rule. A Level 0 character is "recommended" a job (line 35) but stays Jobless, and the document does not say when or how the choice is made, or whether a job can change later. Lines 56-57 state that the user chooses, but open decision 1 (line 275) lists the same question as unresolved.

9. Severity: Major
Affected Scope: Attributes (lines 150-156); mockup page 8
Strength, Endurance and Mobility have no scale, formula or effect. The document says growth "should consider volume, consistency and exercise category" but does not say whether attributes affect job eligibility, visuals or anything else. Training outside the three listed categories (for example swimming, HIIT or sports) has no mapping.

10. Severity: Major
Affected Scope: Section 8 safeguards (lines 217-219, 222) vs. permanent death (lines 110, 213)
"Correcting historical workouts triggers deterministic recalculation" conflicts with "Death is irreversible". The document does not say what happens if a user backfills or corrects a workout that would have prevented the miss that killed the character. It also does not say how ruleset versioning interacts with recalculation: whether old events are recalculated under old or new rules.

11. Severity: Major
Affected Scope: Sprite and evolution assets (lines 36, 141-149, 158-160, 300)
Only one Level 0 GIF is "supplied". The document never says who produces the job-specific appearances and the equipment evolutions at Level 5, 10, 20 and 30, or when. It is also unclear whether the 8 frames are a walk animation or 8 facing directions. Line 159 says "each direction", and the contact sheet looks like a turnaround. This changes how the layering guidance applies.

12. Severity: Major
Affected Scope: Section 7 (lines 163-202); concept board (lines 6, 299, pages 1 and 12)
The document does not separate existing screens from new ones. The mockup is titled "TODAY" while the table says "Home". The document does not say whether Character, Recovery and Legacy become new tabs (the concept board's tab bar has only Home, History, Programs and More) or sit under More. The page 1 concept board is labeled "reimagined", but the document does not say whether a UI redesign is in scope.

13. Severity: Major
Affected Scope: Recovery (lines 120-129)
"Recovery check-in" has no defined content: what the user does or enters is never stated. "Affected training areas" are not mapped to sessions or exercises, so the reader cannot tell how "covered sessions" are decided, or whether the user picks them one by one.

14. Severity: Nit
Affected Scope: Miss sequence table (lines 91-95) vs. balancing table (line 263)
The document does not say whether "consecutive" means consecutive planned sessions, or whether a completed workout resets the counter. The rows for "Third" and "Fourth and later" are identical. Line 263 labels -15/-7 as "Repeated misses", which could be read to include the second miss (-10/-5).

15. Severity: Nit
Affected Scope: lines 82, 52, 148-149
Level 15 is required for Master, but the threshold table stops at 10 ("Increasing requirements"). Level 15, 20 and 30 have no XP values, so Master eligibility cannot be computed even as an illustration.

16. Severity: Nit
Affected Scope: Vitality states (lines 104-109)
The bands are given as percentages, while vitality is an absolute value starting at 100. The document does not state the maximum, or whether vitality can go above 100.

17. Severity: Nit
Affected Scope: lines 72, 112
"Meaningful training milestone" is left undefined ("define... carefully"). "v1" in line 112 is not tied to any release definition.

18. Severity: Nit
Affected Scope: Document metadata (line 301)
The document has no author, date, owner or approval status beyond "Version 1.0 proposal".

19. Severity: Nit
Affected Scope: Layout on pages 1, 3 and 9
On page 1, the "Core vision" box overlaps the concept-board caption. On page 3, the "qualifying week" box clips the Master table row. On page 9, the event-flow box clips "should not directly mutate XP, vitality or character state."

Verdict: not self-contained. There is 1 Blocker: no way for vitality to recover. There are 12 Majors. The main gaps are an undefined schedule and miss-detection source, an undefined approval mechanism, an undefined "qualifying" criterion, and ambiguity over which "user" made which decision.
