import os
import SwiftUI
import WorkoutCore

/// What the NOW card is logging: a planned set, or an exercise added during
/// the session (off-program, or every set in a free session).
enum NowItem: Equatable {
    case planned(PlannedSet)
    case adHoc(name: String, timed: Bool)

    var exerciseName: String {
        switch self {
        case .planned(let p): p.exerciseName
        case .adHoc(let name, _): name
        }
    }

    var isTimed: Bool {
        switch self {
        case .planned(let p): p.isTimed
        case .adHoc(_, let timed): timed
        }
    }

    /// A warm-up planned in the program (2026-12-07).
    var isPlannedWarmUp: Bool {
        if case .planned(let p) = self { return p.isWarmUp }
        return false
    }

    /// Key for the set's draft (glance pass §2).
    var draftKey: String {
        switch self {
        case .planned(let p): p.id
        case .adHoc(let name, _): "adhoc:\(name)"
        }
    }
}

/// The values the NOW card suggests before the lifter types (glance pass §2).
/// Recomputed on every reload and NOW change; drafts override it per field.
struct Suggestion: Equatable {
    enum WeightSource: Equatable {
        case thisSession, lastTime(Date), none
        /// The sheet's weight, the first time the lift is logged
        /// (JBN-decision 2026-12-02).
        case program
        /// Effort-Aware v1 §5: one step up from last time, with its reason;
        /// or a progression rule's result, up or deload (2026-12-04).
        case heavier(String)
    }

    var weight = ""
    /// The unit `weight` is in: last time's own unit (per-set unit, decision 3),
    /// or the session's choice for this exercise (decision 2).
    var weightUnit: WeightUnit?
    var weightSource = WeightSource.none
    var reps = ""
    var repsFromTargetLow = false
    /// The RPE of the set the weight came from, shown in its caption.
    var sourceRPE: Int?
    /// For a heavier suggestion: last time's weight, for "Use 135".
    var lastWeight: Weight?
}

/// A write captured at the tap, replayed exactly by Retry (glance pass §1).
enum PendingRetry {
    case log(NowItem, SetKind, weight: String, unit: WeightUnit, reps: String, rpe: Int?, pain: Bool,
             plates: PlateLoad?, sessionId: UUID)
    case undo(eventId: UUID, sessionId: UUID)
    case skip(PlannedSet, sessionId: UUID)
    /// "Skip warm-ups": every pending planned warm-up of this exercise's slot
    /// is logged as skipped, and NOW moves to its first working set.
    case skipWarmUps(PlannedSet, sessionId: UUID)
    case activity(ActivityLogged)
    case finish(sessionId: UUID)
}

/// The session screen with the guided NOW card (design entry #63; glance pass
/// §1-§3).
struct SessionScreen: View {
    let sessionId: UUID
    @Environment(EventStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @AppStorage(UnitSetting.key) private var unitRaw = UnitSetting.regionDefault.rawValue

    @State private var session: SessionView?
    @State private var version: VersionView?
    @State private var plan: [PlannedSet] = []
    @State private var logged: [SetView] = []
    @State private var activities: [ActivityView] = []
    /// An exercise added during the session (takes precedence while active).
    @State private var adHoc: NowItem?
    /// A set picked in All sets; suppresses the Undo hold while active.
    /// Saved per session in `PickMemory` (option C, 2026-12-04).
    @State private var picked: PlannedSet?
    /// The saved pick is read back once, on the first reload with a plan.
    @State private var pickRestored = false
    @State private var hold: (planned: PlannedSet, voidId: UUID, targetId: UUID)?
    @State private var holdHasValues = false
    @State private var hideLastLogged = false
    /// Re-read from storage on every reload: a cache, not a source of truth.
    @State private var lastLogged: SetView?
    @State private var lastLoggedRPE: Int?
    /// Effort-Aware v1 §4: today's readiness check. Saved on the session's
    /// first logged set; read back from it after a relaunch.
    @State private var readiness: Readiness?
    @State private var readinessDone = false
    /// Exercises with a pain flag in this session (v1 §6).
    @State private var painToday: Set<String> = []
    /// The program's progression rules per exercise name (2026-12-04).
    @State private var rules: [String: ProgressionRule] = [:]
    /// Plate entry for each set, while it's being entered (in memory).
    @State private var plateLoads: [String: PlateLoad] = [:]
    /// Plate entry shown or hidden per exercise; remembered across sessions.
    @State private var platesShown: [String: Bool] = [:]
    private let plateSettings = PlateSettings()
    @State private var drafts = DraftBook()
    /// The kg/lb switch, per exercise, for the rest of this session
    /// (per-set unit, decision 2). Held in memory like drafts.
    @State private var sessionUnits: [String: WeightUnit] = [:]
    @State private var suggestion = Suggestion()
    @State private var locked = false
    @State private var successCount = 0
    @State private var errorCount = 0
    @State private var saveError: String?
    @State private var pendingRetry: PendingRetry?
    @State private var signpostState: OSSignpostIntervalState?
    @State private var signpostPreviousId: UUID?
    @State private var showList = false
    @State private var showAddExercise = false
    @State private var showAddActivity = false
    @State private var confirmFinish = false
    /// Set after Finish: the Workout Complete sheet (redesign 2026-12-01).
    @State private var completion: WorkoutSummary?
    @FocusState private var focusedField: String?

    private var unit: WeightUnit { WeightUnit(rawValue: unitRaw) ?? .kg }

    private var nowPlanned: PlannedSet? {
        SetSequence.now(plan: plan, logged: logged, picked: picked, hold: hold?.planned)
    }

    private var nowItem: NowItem? {
        if let adHoc { return adHoc }
        return nowPlanned.map(NowItem.planned)
    }

    private var nextPlanned: PlannedSet? {
        adHoc == nil ? SetSequence.next(plan: plan, logged: logged, now: nowPlanned) : nil
    }

    private var headerText: String {
        if session?.isFree == false, !plan.isEmpty {
            let p = SetProgress.progress(plan: plan, logged: logged)
            return "\(p.done) of \(p.total) sets logged"
        }
        let n = logged.filter(SetProgress.isWorking).count
        return "\(n) sets logged"
    }

    var body: some View {
        ScrollViewReader { scroller in
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.gutter) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(session?.dayLabel ?? "Free session").font(.title2.bold())
                    Text(headerText)
                        .foregroundStyle(Theme.textSecondary)
                        .accessibilityIdentifier("loggedCountLabel")
                }
                .padding(.top, 8)
                .id("sessionTop")

                if let saveError {
                    errorRow(saveError)
                }

                if let last = lastLogged, !hideLastLogged, session?.finishedAt == nil {
                    lastLoggedLine(last)
                }

                if showsReadinessCheck {
                    readinessCheck
                }

                if let item = nowItem {
                    nowCard(item)
                } else {
                    Text(plan.isEmpty ? "Add an exercise or an activity." : "All planned sets are logged.")
                        .foregroundStyle(Theme.textSecondary)
                        .glassCard()
                }

                if let next = nextPlanned {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Next").font(.subheadline).foregroundStyle(Theme.textSecondary)
                        Text(next.exerciseName).font(.headline)
                        HStack {
                            Chip(text: next.positionText, symbol: "square.stack.3d.up")
                            Chip(text: next.targetText, color: Theme.blue)
                        }
                    }
                    .glassCard()
                }

                if !activities.filter({ !$0.voided }).isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        CardHeader(title: "Activities")
                        ForEach(activities.filter { !$0.voided }) { a in
                            Label("\(a.kind.capitalized) · \(a.durationMinutes) min", systemImage: "figure.walk")
                        }
                    }
                    .glassCard()
                }

                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        if !plan.isEmpty {
                            Button("All sets") { showList = true }
                                .buttonStyle(SecondaryButtonStyle())
                                .accessibilityIdentifier("allSetsButton")
                        }
                        addMenu
                    }
                    Button("Finish session") { confirmFinish = true }
                        .buttonStyle(PrimaryButtonStyle(color: Theme.red.opacity(0.85)))
                        .accessibilityIdentifier("finishButton")
                }
            }
            .padding(.horizontal, Theme.gutter)
            .padding(.bottom, Theme.gutter)
            // Tapping anywhere outside a field closes the number pad. Buttons
            // and fields inside still take their own taps.
            .contentShape(Rectangle())
            .onTapGesture { focusedField = nil }
        }
        .scrollDismissesKeyboard(.interactively)
        // After a set is saved, show the Last logged line (glance pass: the
        // lifter puts the phone down knowing it saved).
        .onChange(of: successCount) {
            focusedField = nil
            withAnimation(.easeOut(duration: 0.2)) { scroller.scrollTo("sessionTop", anchor: .top) }
        }
        }
        .background(Theme.screenBackground)
        .navigationTitle("Session")
        .navigationBarTitleDisplayMode(.inline)
        // No keyboard Done bar (JBN-decision, 2026-11-29: with a hardware keyboard it
        // floats over Finish session). The pad closes on scroll, on a tap
        // outside a field, and when a set is saved.
        .sensoryFeedback(.success, trigger: successCount)
        .sensoryFeedback(.error, trigger: errorCount)
        .task(id: store.revision) { reload() }
        .onChange(of: nowItem?.draftKey, initial: true) { suggestion = suggestion(for: nowItem) }
        .onChange(of: picked) { if pickRestored { PickMemory.save(picked, session: sessionId) } }
        .sheet(isPresented: $showList) {
            SessionListView(plan: plan, logged: logged, locked: locked, onSelect: { p in
                picked = p
                showList = false
            }, onSkip: { p in
                startWrite(.skip(p, sessionId: sessionId))
            })
        }
        .sheet(isPresented: $showAddExercise) {
            AddExerciseView(defaultUnit: unit) { name, timed, first in
                let item = NowItem.adHoc(name: name, timed: timed)
                adHoc = item
                // The first set entered in the sheet is logged right away
                // (JBN-decision, 2026-12-01), in the unit chosen there.
                guard let first else { return }
                if !timed { sessionUnits[name] = first.unit }
                startWrite(.log(item, .prescribed, weight: first.weight, unit: first.unit, reps: String(first.count),
                                rpe: nil, pain: false, plates: nil, sessionId: sessionId))
            }
        }
        .sheet(isPresented: $showAddActivity) {
            AddActivityView { kind, minutes, note in
                startWrite(.activity(ActivityLogged(activityId: UUIDv7.make(), sessionId: sessionId,
                                                    kind: kind, durationMinutes: minutes, note: note)))
            }
        }
        .sheet(item: $completion) { summary in
            WorkoutCompleteView(summary: summary) {
                completion = nil
                dismiss()
            }
        }
        .confirmationDialog("Finish this session?", isPresented: $confirmFinish, titleVisibility: .visible) {
            Button("Finish") { finishWhenUnlocked() }
                .accessibilityIdentifier("confirmFinishButton")
        } message: {
            Text("Unlogged sets stay unlogged.")
        }
    }

    // MARK: - Views

    private func errorRow(_ message: String) -> some View {
        HStack {
            Text(message).foregroundStyle(Theme.red).font(.footnote)
            Spacer()
            if pendingRetry != nil {
                Button("Retry") { retry() }
                    .disabled(locked)
                    .accessibilityIdentifier("retryButton")
            }
        }
        .glassCard()
    }

    private func lastLoggedLine(_ s: SetView) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.green)
            Text("Last logged · \(lastLoggedText(s))")
                .font(.subheadline)
                .accessibilityIdentifier("lastLoggedLine")
            Spacer()
            Button("Undo") { startWrite(.undo(eventId: s.eventId, sessionId: sessionId)) }
                .font(.subheadline.weight(.semibold))
                .disabled(locked)
                .accessibilityIdentifier("undoButton")
        }
        .glassCard()
    }

    /// The NOW card: large, high-contrast, readable mid-set.
    @ViewBuilder
    private func nowCard(_ item: NowItem) -> some View {
        let key = item.draftKey
        VStack(alignment: .leading, spacing: 14) {
            Text("NOW").font(.caption.weight(.bold)).foregroundStyle(Theme.accent)
            Text(item.exerciseName)
                .font(.title.bold())
                .accessibilityIdentifier("nowExercise")
            if case .planned(let p) = item {
                Chip(text: p.positionText, symbol: "square.stack.3d.up")
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("setChip")
                Text(p.targetText)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(p.isDropSet ? Theme.orange : Theme.blue)
                    .accessibilityIdentifier("targetHeadline")
                if let rpe = p.targetRPE {
                    Text(RepsLeft.target(rpe))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.textSecondary)
                        .accessibilityIdentifier("targetRPE")
                }
                if let note = p.note {
                    Text("Program note: \(note)").font(.footnote).foregroundStyle(Theme.textSecondary)
                }
                if let hold, hold.planned == p, holdHasValues {
                    Label("Restored · edit and log again", systemImage: "arrow.uturn.backward.circle")
                        .font(.subheadline)
                        .foregroundStyle(Theme.orange)
                        .accessibilityIdentifier("restoredBanner")
                }
            }
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    bigField(title: "Weight", text: binding(.weight, key: key, suggestion: suggestion.weight),
                             keyboard: .decimalPad, id: "weightField", caption: weightCaption(key),
                             accessory: AnyView(unitSwitch(item)))
                    if !item.isTimed {
                        Button(isPlatesShown(item) ? "Hide plates" : "Plates") { togglePlates(item) }
                            .font(.caption.weight(.semibold))
                            .accessibilityIdentifier("platesButton")
                    }
                    if case .heavier = suggestion.weightSource, !drafts.isTouched(key: key, field: .weight),
                       let last = suggestion.lastWeight {
                        Button("Use \(last.storageString)") {
                            drafts.edit(key: key, field: .weight, text: last.converted(to: entryUnit(item)).storageString)
                        }
                        .font(.caption.weight(.semibold))
                        .accessibilityIdentifier("useLastWeightButton")
                    }
                    if let hint = otherUnitHint(item) {
                        Text(hint).font(.caption2).foregroundStyle(Theme.textSecondary)
                            .accessibilityIdentifier("otherUnitHint")
                    }
                }
                bigField(title: item.isTimed ? "Seconds" : "Reps", text: binding(.reps, key: key, suggestion: suggestion.reps),
                         keyboard: .numberPad, id: "repsField", caption: repsCaption(key))
            }
            if !item.isTimed, isPlatesShown(item) {
                PlatePanel(load: plateBinding(item)) { bar in
                    plateSettings.setBar(bar, for: item.exerciseName, unit: entryUnit(item))
                }
            }
            if !item.isTimed {
                rpeChips(key: key)
            }
            painToggle(key: key)
            if painToday.contains(item.exerciseName) {
                Text("Heavier suggestions are off for \(item.exerciseName). If pain continues, stop the exercise and get advice.")
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .accessibilityIdentifier("painNote")
            }
            // A planned warm-up logs as a warm-up (JBN-decision 2026-12-07, W3 A).
            Button("Log set") { logTapped(item, kind: item.isPlannedWarmUp ? .warmup : .prescribed) }
                .buttonStyle(PrimaryButtonStyle(color: Theme.accent))
                .disabled(locked)
                .accessibilityIdentifier("logSetButton")
            HStack(spacing: 10) {
                if case .planned(let p) = item, p.isWarmUp {
                    // The menu would log a second, unplanned warm-up here.
                    Button("Skip warm-ups") { startWrite(.skipWarmUps(p, sessionId: sessionId)) }
                        .buttonStyle(SecondaryButtonStyle())
                        .disabled(locked)
                        .accessibilityIdentifier("skipWarmUpsButton")
                } else {
                Menu {
                    Button("Warm-up set") { logTapped(item, kind: .warmup) }
                    Button("Extra set") { logTapped(item, kind: .extra) }
                } label: {
                    Text("+ Warm-up or extra set")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Theme.raised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .disabled(locked)
                }
                if case .adHoc = item {
                    Button("Done") { adHoc = nil }.buttonStyle(SecondaryButtonStyle())
                }
            }
        }
        .glassCard(padding: 20)
    }

    /// The unit the lifter types in for this exercise: the session's switch,
    /// else the suggestion's unit (last time's), else the app's unit.
    private func entryUnit(_ item: NowItem) -> WeightUnit {
        sessionUnits[item.exerciseName] ?? suggestion.weightUnit ?? unit
    }

    /// kg | lb (per-set unit). Switching changes the unit for entry and
    /// display only; no saved weight changes.
    private func unitSwitch(_ item: NowItem) -> some View {
        Picker("Unit", selection: Binding(
            get: { entryUnit(item) },
            set: { new in
                sessionUnits[item.exerciseName] = new
                suggestion = suggestion(for: nowItem)
            })) {
            Text("kg").tag(WeightUnit.kg)
            Text("lb").tag(WeightUnit.lb)
        }
        .pickerStyle(.segmented)
        .controlSize(.mini)
        .frame(width: 84)
        .accessibilityIdentifier("unitSwitch")
    }

    /// "≈ 132.5 lb" under the field when typing in the other unit.
    private func otherUnitHint(_ item: NowItem) -> String? {
        let entry = entryUnit(item)
        guard entry != unit,
              let w = Weight(text: drafts.value(for: item.draftKey, field: .weight, suggestion: suggestion.weight), unit: entry)
        else { return nil }
        return "≈ \(w.converted(to: unit).display)"
    }

    // MARK: Plates (JBN's design, 2026-11-30)

    private func isPlatesShown(_ item: NowItem) -> Bool {
        platesShown[item.exerciseName] ?? plateSettings.isShown(for: item.exerciseName)
    }

    private func togglePlates(_ item: NowItem) {
        let on = !isPlatesShown(item)
        platesShown[item.exerciseName] = on
        plateSettings.setShown(on, for: item.exerciseName)
    }

    /// The set's plate load: started empty on this exercise's bar, in the
    /// unit being typed in. Changing it writes the total into the weight
    /// field, which stays editable.
    private func plateBinding(_ item: NowItem) -> Binding<PlateLoad> {
        let key = item.draftKey
        let unit = entryUnit(item)
        return Binding(
            get: {
                if let load = plateLoads[key], load.unit == unit { return load }
                return PlateLoad.empty(bar: plateSettings.bar(for: item.exerciseName, unit: unit), unit: unit)
            },
            set: { load in
                plateLoads[key] = load
                drafts.edit(key: key, field: .weight, text: Weight(value: load.total, unit: load.unit).storageString)
            })
    }

    /// The plates to save with a set: only when they still add up to the
    /// weight being logged (typing a different total drops them).
    private func platesForLog(_ item: NowItem, weightText: String) -> PlateLoad? {
        guard isPlatesShown(item), let load = plateLoads[item.draftKey], load.unit == entryUnit(item),
              let typed = Weight(text: weightText, unit: entryUnit(item)), typed.value == load.total else { return nil }
        return load
    }

    /// Effort-Aware v1 §4: shown when a planned session starts, until the
    /// first choice or the first logged set. Never blocks logging.
    private var showsReadinessCheck: Bool {
        !readinessDone && !plan.isEmpty && session?.finishedAt == nil && logged.allSatisfy(\.voided)
    }

    private var readinessCheck: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("How do you feel today?").font(.subheadline).foregroundStyle(Theme.textSecondary)
            HStack(spacing: 8) {
                ForEach(Readiness.allCases, id: \.self) { r in
                    Button(r.title) {
                        readiness = r
                        readinessDone = true
                        suggestion = suggestion(for: nowItem)
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    .accessibilityIdentifier("readiness-\(r.rawValue)")
                }
                Button("Skip") { readinessDone = true }
                    .buttonStyle(SecondaryButtonStyle())
                    .accessibilityIdentifier("readiness-skip")
            }
        }
        .glassCard()
    }

    /// v1 §6: off by default, for the set being logged.
    private func painToggle(key: String) -> some View {
        let on = drafts.hasPain(key)
        return Button { drafts.togglePain(key: key) } label: {
            Label("Pain", systemImage: "bandage")
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 40)
                .foregroundStyle(on ? Theme.onFill : Theme.textPrimary)
                .background(on ? Theme.orange : Theme.raised,
                            in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("painToggle")
    }

    /// Optional effort as reps left, 0 to 4+ (Effort-Aware v0; saved as RPE,
    /// see `RepsLeft`). Skipping it costs no tap; tapping the chosen value
    /// again clears it.
    private func rpeChips(key: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            (Text("How many more reps could you have done?")
                + Text("  Optional").foregroundStyle(Theme.textSecondary.opacity(0.7)))
                .font(.caption).foregroundStyle(Theme.textSecondary)
            HStack(spacing: 8) {
                ForEach(RepsLeft.choices, id: \.rpe) { choice in
                    let value = choice.rpe
                    let chosen = drafts.rpe(for: key) == value
                    Button { drafts.toggleRPE(key: key, value: value) } label: {
                        Text(choice.label)
                            .font(.title3.weight(.bold).monospacedDigit())
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .foregroundStyle(chosen ? Theme.onFill : Theme.textPrimary)
                            .background(chosen ? Theme.accent : Theme.raised,
                                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(RepsLeft.text(rpe: value))
                    .accessibilityAddTraits(chosen ? .isSelected : [])
                    .accessibilityIdentifier(RepsLeft.identifier(choice.label))
                }
            }
            if let chosen = drafts.rpe(for: key) {
                Text(RepsLeft.meaning(rpe: chosen))
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .accessibilityIdentifier("repsLeftMeaning")
            }
        }
    }

    /// One Add button with a short menu (JBN-decision, 2026-11-29).
    /// Exercises and activities stay separate entries: exercises count toward
    /// sets logged and records, activities don't.
    private var addMenu: some View {
        Menu {
            Button { showAddExercise = true } label: {
                Label {
                    Text("Add exercise")
                    Text("Log sets: weight, reps or seconds")
                } icon: { Image(systemName: "dumbbell") }
            }
            .accessibilityIdentifier("addExerciseMenuItem")
            Button { showAddActivity = true } label: {
                Label {
                    Text("Add activity")
                    Text("Cardio, recovery or other, in minutes")
                } icon: { Image(systemName: "figure.walk") }
            }
            .accessibilityIdentifier("addActivityMenuItem")
        } label: {
            Label("Add", systemImage: "plus")
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(Theme.textPrimary)
                .background(Theme.raised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .accessibilityIdentifier("addMenuButton")
    }

    private func bigField(title: String, text: Binding<String>, keyboard: UIKeyboardType, id: String,
                          caption: String?, accessory: AnyView? = nil) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(title).font(.caption).foregroundStyle(Theme.textSecondary)
                if let accessory {
                    Spacer(minLength: 0)
                    accessory
                }
            }
            .frame(minHeight: 22)
            TextField("–", text: text)
                .keyboardType(keyboard)
                .font(.system(size: 34, weight: .bold, design: .rounded).monospacedDigit())
                .padding(.horizontal, 12)
                .frame(minHeight: 60)
                .background(Theme.raised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .focused($focusedField, equals: id)
                .accessibilityIdentifier(id)
            if let caption {
                Text(caption).font(.caption2).foregroundStyle(Theme.textSecondary)
            }
        }
    }

    private func binding(_ field: DraftBook.Field, key: String, suggestion: String) -> Binding<String> {
        Binding(
            get: { drafts.value(for: key, field: field, suggestion: suggestion) },
            set: { text in
                if text.isEmpty { drafts.clear(key: key, field: field) } else { drafts.edit(key: key, field: field, text: text) }
            })
    }

    private func weightCaption(_ key: String) -> String? {
        guard !drafts.isTouched(key: key, field: .weight) else { return nil }
        switch suggestion.weightSource {
        case .thisSession: return "From this session" + rpeSuffix(suggestion.sourceRPE)
        case .lastTime(let date):
            return "From last time · \(date.formatted(.dateTime.month(.abbreviated).day()))" + rpeSuffix(suggestion.sourceRPE)
        case .heavier(let reason): return reason
        case .program: return "From your program"
        case .none: return nil
        }
    }

    private func rpeSuffix(_ rpe: Int?) -> String { rpe.map { " · " + RepsLeft.text(rpe: $0) } ?? "" }

    private func repsCaption(_ key: String) -> String? {
        guard !drafts.isTouched(key: key, field: .reps), !suggestion.reps.isEmpty else { return nil }
        return suggestion.repsFromTargetLow ? "Suggested · low end of target" : "Suggested"
    }

    /// "Lat pulldown, set 2 · 100 lb × 12" (glance pass §3).
    private func lastLoggedText(_ s: SetView) -> String {
        let position: String
        switch s.kind {
        case .warmup:
            position = "Warm-up"
        case .extra where s.slotRef != nil:
            let extras = logged.filter { !$0.voided && $0.kind == .extra && $0.slotRef == s.slotRef }
                .sorted { $0.loggedAt < $1.loggedAt }
            position = "Extra set \((extras.firstIndex { $0.eventId == s.eventId } ?? 0) + 1)"
        case .extra:
            let same = logged.filter { !$0.voided && $0.kind != .warmup && $0.exerciseName == s.exerciseName && $0.slotRef == nil }
                .sorted { $0.loggedAt < $1.loggedAt }
            position = "set \((same.firstIndex { $0.eventId == s.eventId } ?? 0) + 1)"
        case .prescribed:
            position = "set \(s.setIndex + 1)"
        }
        let rpe = s.eventId == lastLogged?.eventId ? rpeSuffix(lastLoggedRPE) : ""
        return "\(s.exerciseName), \(position) · \(valuesText(s))\(rpe)"
    }

    private func valuesText(_ s: SetView) -> String { SetSequence.valuesText(s, unit: unit) }

    // MARK: - Data

    private func reload() {
        do {
            session = try Projector.session(sessionId, in: store.context)
            if let vid = session?.versionId, let day = session?.dayIndex {
                version = try Projector.version(vid, in: store.context)
                if let json = version?.programJson, plan.isEmpty {
                    plan = SetSequence.plan(program: try CoreBridge.program(json: json), dayIndex: day)
                }
                if let programId = version?.programId {
                    rules = (try? store.progressionRules(programId: programId)) ?? [:]
                }
            }
            // Option C (JBN-decision 2026-12-04): after the screen was rebuilt
            // or the app relaunched, carry on from the saved pick.
            if !pickRestored, !plan.isEmpty {
                pickRestored = true
                if picked == nil { picked = PickMemory.load(session: sessionId, plan: plan) }
            }
            logged = try store.sets(in: sessionId)
            activities = try store.activities(in: sessionId)
            lastLogged = logged.filter { !$0.voided }.max { $0.loggedAt < $1.loggedAt }
            lastLoggedRPE = lastLogged.flatMap { s in (try? store.rpe(for: [s.eventId]))?[s.eventId] }
            let ids = logged.map(\.eventId)
            if let saved = (try? store.sessionReadiness(logged)) ?? nil {
                readiness = Readiness(rawValue: saved)
                readinessDone = true
            }
            if !logged.allSatisfy(\.voided) { readinessDone = true }
            let painful = (try? store.painful(ids)) ?? []
            painToday = Set(logged.filter { painful.contains($0.eventId) && !$0.voided }.map(\.exerciseName))

            let voids = try store.sessionVoids(sessionId: sessionId)
            let newest = try store.newestSetLoggedSeq(sessionId: sessionId)
            hideLastLogged = UndoHold.hidesLastLogged(newestLoggedSeq: newest, voids: voids)
            let byId = Dictionary(logged.map { ($0.eventId, $0) }, uniquingKeysWith: { a, _ in a })
            let found = UndoHold.find(
                newestLoggedSeq: newest, voids: voids,
                targetKind: { byId[$0]?.kind },
                targetPlanned: { id in byId[id].flatMap { SetProgress.planned(for: $0.slotRef, setIndex: $0.setIndex, in: plan) } },
                isCovered: { SetSequence.isLogged($0, in: logged) })
            hold = found
            holdHasValues = false
            if let found, let target = byId[found.targetId], target.status == SetStatus.done.rawValue {
                holdHasValues = true
                if !drafts.hasDraft(key: found.planned.id) {
                    // The restored weight comes back in the unit it was typed in.
                    sessionUnits[target.exerciseName] = target.weightUnit
                    let rpe = (try? store.rpe(for: [target.eventId]))?[target.eventId]
                    let pain = (try? store.painful([target.eventId]))?.contains(target.eventId) ?? false
                    drafts.restore(key: found.planned.id, weight: restoredWeight(target), reps: restoredReps(target),
                                   rpe: rpe, pain: pain)
                }
            }
            // A picked set was logged: carry on from it (its next set), not
            // back to the first set passed over.
            if let p = picked, SetSequence.isLogged(p, in: logged) {
                picked = SetSequence.pendingAfter(p, plan: plan, logged: logged)
            }
            suggestion = suggestion(for: nowItem)

            if let state = signpostState, lastLogged?.eventId != signpostPreviousId {
                Log.signposter.endInterval("logSet", state)
                signpostState = nil
            }
        } catch {
            saveError = "Couldn't load the session: \(error.localizedDescription)"
        }
    }

    private func restoredWeight(_ s: SetView) -> String? {
        s.load.flatMap { Weight(text: $0, unit: s.weightUnit) }?.storageString
    }

    private func restoredReps(_ s: SetView) -> String? {
        (s.durationSeconds ?? s.reps).map(String.init)
    }

    /// Last time's working sets of this exercise (the most recent other
    /// session with it), with their RPE and pain, for the heavier rule.
    private func heavierSuggestion(for p: PlannedSet) -> HeavierSuggestion.Result? {
        guard let all = try? store.sets(exercise: p.exerciseName) else { return nil }
        let working = all.filter {
            $0.sessionId != sessionId && SetProgress.isWorking($0)
        }
        guard let lastSession = working.max(by: { $0.loggedAt < $1.loggedAt })?.sessionId else { return nil }
        let sets = working.filter { $0.sessionId == lastSession }
        let performed = (try? store.currentPerformed(for: sets.map(\.eventId))) ?? [:]
        let last: [HeavierSuggestion.LastSet] = sets.compactMap { s in
            guard let reps = s.reps, let load = s.load, let w = Weight(text: load, unit: s.weightUnit) else { return nil }
            let perf = performed[s.eventId]
            return HeavierSuggestion.LastSet(weight: w, reps: reps, rpe: perf?.rpe.flatMap { Int($0) },
                                             pain: perf?.pain == true)
        }
        // A set without a weight or reps can't show the top was reached.
        guard last.count == sets.count else { return nil }
        return HeavierSuggestion.suggest(target: p.target, targetRPE: p.targetRPE, lastTime: last,
                                         readiness: readiness, painToday: painToday.contains(p.exerciseName))
    }

    /// The exercise's progression result for set 1, or nil for last time's
    /// weight (`Domain/Progression.swift`).
    private func progression(for p: PlannedSet, rule: ProgressionRule) -> Progression.Result? {
        guard let history = try? store.progressionHistory(exercise: p.exerciseName, excluding: sessionId) else { return nil }
        return Progression.suggest(rule: rule, target: p.target, targetRPE: p.targetRPE, history: history,
                                   readiness: readiness, painToday: painToday.contains(p.exerciseName))
    }

    private func lastTime(_ item: NowItem) -> SetView? {
        let index: Int = if case .planned(let p) = item { p.setIndex } else { adHocIndex(item.exerciseName) }
        return try? store.lastTime(exercise: item.exerciseName, setIndex: index, excluding: sessionId)
    }

    private func adHocIndex(_ name: String) -> Int {
        logged.filter { $0.exerciseName == name && $0.kind != .warmup && !$0.voided }.count
    }

    /// Weight from the previous done set of the same exercise in this session,
    /// else from last time; reps from a reps or seconds target's low end, else
    /// from the previous set.
    private func suggestion(for item: NowItem?) -> Suggestion {
        guard let item else { return Suggestion() }
        if case .planned(let p) = item, p.isWarmUp { return warmUpSuggestion(p) }
        var s = Suggestion()
        let inSession = logged.last {
            $0.exerciseName == item.exerciseName && SetProgress.isWorking($0)
        }
        let previous = inSession ?? lastTime(item)
        if let p = previous, let load = p.load, let w = Weight(text: load, unit: p.weightUnit) {
            // Last time's value in its own unit (decision 3), unless the
            // lifter switched this exercise to the other unit (decision 2).
            let target = sessionUnits[item.exerciseName] ?? w.unit
            s.weight = w.converted(to: target).storageString
            s.weightUnit = target
            s.weightSource = inSession != nil ? .thisSession : .lastTime(p.loggedAt)
            s.sourceRPE = (try? store.rpe(for: [p.eventId]))?[p.eventId]
        }
        // The sheet's weight, the first time this lift is logged.
        if previous == nil, case .planned(let p) = item, p.programLoad != nil {
            // Done working sets only: a skipped set never lifted the weight.
            let everLogged = ((try? store.sets(exercise: item.exerciseName)) ?? [])
                .contains(where: SetProgress.isWorking)
            let target = sessionUnits[item.exerciseName] ?? unit
            if let w = SetSequence.programWeight(p.programLoad, everLogged: everLogged, unit: target) {
                s.weight = w.storageString
                s.weightUnit = target
                s.weightSource = .program
            }
        }
        // Automated Progression (2026-12-04): an exercise with a rule uses it
        // for set 1 instead of the heavier rule, up or (deload) down.
        if inSession == nil, case .planned(let p) = item, p.setIndex == 0, let rule = rules[p.exerciseName] {
            if let r = progression(for: p, rule: rule) {
                let target = sessionUnits[item.exerciseName] ?? r.weight.unit
                s.weight = r.weight.converted(to: target).storageString
                s.weightUnit = target
                s.weightSource = .heavier(r.reason)
                s.lastWeight = r.lastWeight
                s.sourceRPE = nil
            }
        }
        // Effort-Aware v1 §5: set 1 of an exercise not yet done today.
        else if inSession == nil, case .planned(let p) = item, p.setIndex == 0,
           let heavier = heavierSuggestion(for: p) {
            let target = sessionUnits[item.exerciseName] ?? heavier.weight.unit
            s.weight = heavier.weight.converted(to: target).storageString
            s.weightUnit = target
            s.weightSource = .heavier(heavier.reason)
            s.lastWeight = heavier.lastWeight
            s.sourceRPE = nil
        }
        if case .planned(let p) = item {
            switch p.target {
            case .reps(let q):
                s.reps = "\(q.lo)"
                s.repsFromTargetLow = true
            case .seconds(let q):
                s.reps = "\(q.lo)"
            default:
                s.reps = previous?.reps.map(String.init) ?? ""
            }
        } else {
            s.reps = (item.isTimed ? previous?.durationSeconds : previous?.reps).map(String.init) ?? ""
        }
        return s
    }

    /// A planned warm-up's values (JBN-decision 2026-12-07, W2 B): the weight
    /// of the last planned warm-up of this exercise at the same position,
    /// else the program's warm-up weight, else empty. Never a working set's
    /// weight and never a heavier suggestion. Reps from the target's low end.
    private func warmUpSuggestion(_ p: PlannedSet) -> Suggestion {
        var s = Suggestion()
        let target = sessionUnits[p.exerciseName]
        if let last = try? store.lastPlannedWarmUp(exercise: p.exerciseName, position: p.setIndex, excluding: sessionId),
           let load = last.load, let w = Weight(text: load, unit: last.weightUnit) {
            let unit = target ?? w.unit
            s.weight = w.converted(to: unit).storageString
            s.weightUnit = unit
            s.weightSource = .lastTime(last.loggedAt)
        } else if let w = SetSequence.programWeight(p.programLoad, everLogged: false, unit: target ?? unit) {
            s.weight = w.storageString
            s.weightUnit = target ?? unit
            s.weightSource = .program
        }
        switch p.target {
        case .reps(let q), .seconds(let q):
            s.reps = "\(q.lo)"
            s.repsFromTargetLow = SetSequence.repsSuggestionIsTargetLow(p)
        default:
            break
        }
        return s
    }

    // MARK: - Writes

    /// Log set and the warm-up/extra menu: capture the values on screen now.
    private func logTapped(_ item: NowItem, kind: SetKind) {
        let key = item.draftKey
        // A weight that isn't a number ("." alone) is refused, not saved as 0
        // or dropped (TestFlight feedback).
        let weightText = drafts.value(for: key, field: .weight, suggestion: suggestion.weight)
            .trimmingCharacters(in: .whitespaces)
        if !item.isTimed, !weightText.isEmpty, Weight(text: weightText, unit: entryUnit(item)) == nil {
            errorCount += 1
            saveError = "“\(weightText)” isn't a weight. Enter a number like 135 or 52.5, or leave it blank."
            return
        }
        startWrite(.log(item, kind,
                        weight: drafts.value(for: key, field: .weight, suggestion: suggestion.weight),
                        unit: entryUnit(item),
                        reps: drafts.value(for: key, field: .reps, suggestion: suggestion.reps),
                        rpe: item.isTimed ? nil : drafts.rpe(for: key),
                        pain: drafts.hasPain(key),
                        plates: platesForLog(item, weightText: weightText),
                        sessionId: sessionId))
    }

    private func retry() {
        guard let action = pendingRetry else { return }
        startWrite(action)
    }

    /// Finish confirmed: within the 700 ms after a log or skip the lock is
    /// still on, and `startWrite` would drop the finish without a word. Wait
    /// for the lock to clear (at most 2 s), then finish.
    private func finishWhenUnlocked() {
        Task {
            for _ in 0..<40 where locked { try? await Task.sleep(for: .milliseconds(50)) }
            startWrite(.finish(sessionId: sessionId))
        }
    }

    /// The guard: rejected while locked; otherwise locks before the write.
    private func startWrite(_ action: PendingRetry) {
        guard !locked else {
            Log.session.notice("tap ignored by the lock session=\(sessionId, privacy: .public)")
            return
        }
        locked = true
        perform(action)
    }

    private func unlockAfterCooldown() {
        Task {
            try? await Task.sleep(for: .milliseconds(700))
            locked = false
        }
    }

    private func succeeded() {
        successCount += 1
        saveError = nil
        pendingRetry = nil
        unlockAfterCooldown()
    }

    private func failed(_ action: PendingRetry, _ error: Error) {
        errorCount += 1
        saveError = "Not saved: \(error.localizedDescription)"
        pendingRetry = action
        locked = false
        if let state = signpostState {
            Log.signposter.endInterval("logSet", state)
            signpostState = nil
        }
    }

    /// One write, checked against fresh data in the same main-actor step.
    private func perform(_ action: PendingRetry) {
        do {
            switch action {
            case .log(let item, let kind, let weightText, let weightUnit, let repsText, let rpe, let pain, let plates, _):
                let start = try startEvents()
                let fresh = try store.sets(in: sessionId)
                if case .planned(let p) = item, !SetProgress.shouldWrite(p, kind: kind, logged: fresh) {
                    Log.session.notice("duplicate set blocked session=\(sessionId, privacy: .public) set=\(p.setIndex, privacy: .public)")
                    successCount += 1
                    pendingRetry = nil
                    saveError = nil
                    unlockAfterCooldown()
                    return
                }
                signpostPreviousId = lastLogged?.eventId
                signpostState = Log.signposter.beginInterval("logSet", id: Log.signposter.makeSignpostID())
                try store.append(start + [.setLogged(setLogged(item, kind: kind, weightText: weightText,
                                                               weightUnit: weightUnit, repsText: repsText, rpe: rpe,
                                                               pain: pain, plates: plates, fresh: fresh))])
                // A planned warm-up has its own draft, cleared like a working set's.
                let planned = kind == .prescribed || item.isPlannedWarmUp
                if planned { plateLoads[item.draftKey] = nil }
                drafts.commit(key: item.draftKey, kind: planned ? .prescribed : kind)
                succeeded()

            case .undo(let eventId, _):
                guard let target = try store.setView(eventId: eventId), !target.voided else {
                    succeeded() // already voided: nothing to do
                    return
                }
                try store.append(.setVoided(TargetEvent(targetEventId: eventId, reason: VoidReason.undo.rawValue)))
                if target.kind == .prescribed {
                    picked = nil
                    adHoc = nil
                }
                succeeded()

            case .skip(let p, _):
                let fresh = try store.sets(in: sessionId)
                guard SetProgress.shouldWrite(p, kind: p.isWarmUp ? .warmup : .prescribed, logged: fresh) else {
                    Log.session.notice("duplicate set blocked session=\(sessionId, privacy: .public) set=\(p.setIndex, privacy: .public)")
                    succeeded()
                    return
                }
                try store.append(.setLogged(skipEvent(p)))
                drafts.commit(key: p.id, kind: .prescribed)
                succeeded()

            case .skipWarmUps(let p, _):
                let fresh = try store.sets(in: sessionId)
                let pending = plan.filter { $0.isWarmUp && $0.slotRef == p.slotRef && !SetSequence.isLogged($0, in: fresh) }
                if !pending.isEmpty {
                    // One save for all of them: a failure partway left some skipped.
                    try store.append(try startEvents() + pending.map { .setLogged(skipEvent($0)) })
                }
                for w in pending { drafts.commit(key: w.id, kind: .prescribed) }
                // A picked warm-up stays picked: the reload sees it covered and
                // moves on to its exercise's first working set. Clearing it sent
                // NOW back to an earlier exercise left unfinished.
                succeeded()

            case .activity(let a):
                try store.append(try startEvents() + [.activityLogged(a)])
                succeeded()

            case .finish:
                // An empty free session was never written: just leave.
                guard let started = try Projector.session(sessionId, in: store.context) else {
                    succeeded()
                    dismiss()
                    return
                }
                try store.append(.sessionFinished(SessionFinished(sessionId: sessionId)))
                PickMemory.save(nil, session: sessionId)
                succeeded()
                completion = WorkoutSummary.compute(sessionId: sessionId, sets: try store.sets(in: sessionId),
                                                    startedAt: started.startedAt, finishedAt: Date(),
                                                    unit: unit, store: store)
            }
        } catch {
            failed(action, error)
        }
    }

    /// A free session starts in the diary with its first entry (see
    /// `HomeView.startFree`), so leaving an empty one saves nothing.
    /// `SessionStarted` for a free session not started yet, or nothing. The
    /// caller saves it in the same append as the first entry: two saves left
    /// an empty open session when the second failed.
    private func startEvents() throws -> [DiaryEvent] {
        guard try Projector.session(sessionId, in: store.context) == nil else { return [] }
        return [.sessionStarted(SessionStarted(sessionId: sessionId, versionId: nil, dayIndex: nil, week: nil))]
    }

    private func setLogged(_ item: NowItem, kind: SetKind, weightText: String, weightUnit: WeightUnit, repsText: String,
                           rpe: Int?, pain: Bool, plates: PlateLoad?, fresh: [SetView]) -> SetLogged {
        var event = baseSetLogged(item, kind: kind, weightText: weightText, weightUnit: weightUnit,
                                  repsText: repsText, rpe: rpe, fresh: fresh)
        if pain { event.performed.pain = true }
        event.performed.plates = plates
        // v1 §4: the readiness choice rides on the session's first set.
        if fresh.allSatisfy(\.voided) { event.readiness = readiness?.rawValue }
        return event
    }

    private func baseSetLogged(_ item: NowItem, kind: SetKind, weightText: String, weightUnit: WeightUnit,
                               repsText: String, rpe: Int?, fresh: [SetView]) -> SetLogged {
        let number = Int(repsText.trimmingCharacters(in: .whitespaces))
        // Saved exactly as typed, in the unit it was typed in (per-set unit, G2).
        let weight = Weight(text: weightText, unit: weightUnit)
        let performed = Performed(reps: item.isTimed ? nil : number, load: weight?.storageString, unit: weightUnit,
                                  durationSeconds: item.isTimed ? number : nil, distance: nil,
                                  rpe: rpe.map(String.init), status: .done, note: nil)
        switch item {
        case .planned(let p):
            let index: Int = switch kind {
            case .prescribed, .warmup: p.setIndex
            case .extra: p.setCount + fresh.filter { $0.slotRef == p.slotRef && $0.kind == .extra }.count
            }
            // A planned warm-up keeps its group index and the slot snapshot,
            // which tell it apart from a warm-up logged from the menu (JBN,
            // 2026-12-07, requirement 1). The menu is hidden on a warm-up card.
            let planned = kind == .prescribed || (kind == .warmup && p.isWarmUp)
            return SetLogged(
                sessionId: sessionId, versionId: version?.versionId, dayIndex: session?.dayIndex,
                slotRef: p.slotRef, memberIndex: p.memberIndex, roundIndex: p.roundIndex, setIndex: index,
                setKind: kind, exerciseName: p.exerciseName,
                setGroupIndex: planned ? p.setGroupIndex : nil,
                techniqueKind: kind == .prescribed && p.isDropSet ? "drop_set" : nil,
                performed: performed,
                prescriptionSnapshot: planned
                    ? version.flatMap { CoreBridge.snapshot(programJson: $0.programJson, slot: p.slotRef) } : nil)
        case .adHoc(let name, _):
            let index = fresh.filter { $0.exerciseName == name && $0.kind != .warmup }.count
            return SetLogged(
                sessionId: sessionId, versionId: version?.versionId, dayIndex: session?.dayIndex,
                slotRef: nil, memberIndex: nil, roundIndex: index, setIndex: index,
                setKind: kind == .prescribed ? .extra : kind, exerciseName: name,
                setGroupIndex: nil, techniqueKind: nil, performed: performed, prescriptionSnapshot: nil)
        }
    }

    /// The prescribed event (or planned warm-up) with status skipped and no
    /// values (glance pass §4).
    private func skipEvent(_ p: PlannedSet) -> SetLogged {
        SetLogged(
            sessionId: sessionId, versionId: version?.versionId, dayIndex: session?.dayIndex,
            slotRef: p.slotRef, memberIndex: p.memberIndex, roundIndex: p.roundIndex, setIndex: p.setIndex,
            setKind: p.isWarmUp ? .warmup : .prescribed, exerciseName: p.exerciseName, setGroupIndex: p.setGroupIndex,
            techniqueKind: p.isDropSet ? "drop_set" : nil,
            performed: Performed(reps: nil, load: nil, unit: unit, durationSeconds: nil, distance: nil, rpe: nil,
                                 status: .skipped, note: nil),
            prescriptionSnapshot: version.flatMap { CoreBridge.snapshot(programJson: $0.programJson, slot: p.slotRef) })
    }
}
