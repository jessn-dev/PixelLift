import SwiftData
import SwiftUI
import WorkoutCore

/// Sessions by date (design entry #66).
struct HistoryView: View {
    @Environment(\.floatingBarInset) private var barInset
    @Environment(EventStore.self) private var store
    @Query(sort: \SessionView.startedAt, order: .reverse) private var allSessions: [SessionView]
    /// Planned set count per session (program day), for the rings.
    @State private var plannedTotals: [UUID: Int] = [:]
    /// A day picked in the calendar: the list shows only its sessions.
    @State private var selectedDay: Date?

    /// Days with at least one session with entries, from the records.
    private var trainedDays: Set<Date> { Set(sessions.map { Calendar.current.startOfDay(for: $0.startedAt) }) }

    private var shownSessions: [SessionView] {
        guard let day = selectedDay else { return sessions }
        return sessions.filter { Calendar.current.isDate($0.startedAt, inSameDayAs: day) }
    }
    @Query private var allSets: [SetView]
    @Query private var allActivities: [ActivityView]

    /// Sessions with at least one entry left (JBN-decision, 2026-11-30: an empty
    /// session isn't kept). Older builds wrote a free session as soon as it
    /// started; those empty ones are hidden here.
    private var sessions: [SessionView] {
        let used = Set(allSets.filter { !$0.voided }.map(\.sessionId))
            .union(allActivities.filter { !$0.voided }.map(\.sessionId))
        return allSessions.filter { used.contains($0.sessionId) }
    }

    var body: some View {
        List {
            Section {
                TrainingCalendar(trainedDays: trainedDays, selected: $selectedDay)
                    .listRowBackground(Theme.card)
            }
            Section(selectedDay.map { $0.formatted(date: .abbreviated, time: .omitted) } ?? "All workouts") {
            if shownSessions.isEmpty {
                Text("No sessions yet").foregroundStyle(Theme.textSecondary).listRowBackground(Theme.card)
            }
            ForEach(shownSessions) { s in
            NavigationLink {
                SessionDetailView(sessionId: s.sessionId)
            } label: {
                let planned = plannedTotals[s.sessionId]
                let done = loggedCount(s.sessionId, planned: planned != nil)
                HStack(spacing: 14) {
                    ProgressRing(fraction: planned.map { $0 > 0 ? Double(done) / Double($0) : 1 } ?? 1)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(s.dayLabel ?? "Free session").font(.headline)
                        Text(planned.map { "\(done) / \($0) sets" } ?? "\(done) sets")
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(Theme.textSecondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 3) {
                        Text(s.startedAt, format: .dateTime.month(.abbreviated).day())
                        if s.finishedAt == nil { Text("open").foregroundStyle(Theme.orange) }
                    }
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                }
                .padding(.vertical, 4)
                .accessibilityElement(children: .combine)
            }
            .listRowBackground(Theme.card)
            }
            }
        }
        // The diary revision, not the session count: an erase and restore with
        // the same number of sessions left the old totals.
        .task(id: store.revision) { loadPlannedTotals() }
        .scrollContentBackground(.hidden)
        .contentMargins(.bottom, barInset, for: .scrollContent)
        .background(Theme.screenBackground)
        .navigationTitle("History")
    }

    /// Sets done, not voided: planned sets for a program day (to compare
    /// with the plan), every working set for a free session. Warm-ups and
    /// skipped sets never count: skipping 6 of 10 showed "10 of 10".
    private func loggedCount(_ session: UUID, planned: Bool) -> Int {
        allSets.filter {
            $0.sessionId == session && SetProgress.isWorking($0) && (!planned || $0.kind == .prescribed)
        }.count
    }

    /// Each planned session's set count, from its program day (one parse per
    /// version and day).
    private func loadPlannedTotals() {
        var cache: [String: Int] = [:]
        var totals: [UUID: Int] = [:]
        for s in allSessions {
            guard let vid = s.versionId, let day = s.dayIndex else { continue }
            let key = "\(vid)-\(day)"
            if cache[key] == nil,
               let json = (try? Projector.version(vid, in: store.context))?.programJson,
               let program = try? CoreBridge.program(json: json) {
                cache[key] = SetProgress.workingCount(SetSequence.plan(program: program, dayIndex: day))
            }
            if let n = cache[key] { totals[s.sessionId] = n }
        }
        plannedTotals = totals
    }
}

/// One session's sets and activities, with Correct and Void (design entry #66).
struct SessionDetailView: View {
    let sessionId: UUID
    @Environment(EventStore.self) private var store
    @AppStorage(UnitSetting.key) private var unitRaw = UnitSetting.regionDefault.rawValue
    @State private var sets: [SetView] = []
    @State private var activities: [ActivityView] = []
    @State private var plan: [PlannedSet] = []
    @State private var editing: SetView?
    @State private var error: String?
    /// Each set's current RPE, read from the diary (Effort-Aware v0).
    @State private var rpeBySet: [UUID: Int] = [:]
    @State private var painSets: Set<UUID> = []
    @State private var platesBySet: [UUID: PlateLoad] = [:]

    private var unit: WeightUnit { WeightUnit(rawValue: unitRaw) ?? .kg }

    var body: some View {
        List {
            if let error { Text(error).foregroundStyle(.red) }
            Section("Sets") {
                ForEach(sets) { s in
                    let canCorrect = !s.voided && timed(s) != nil
                    Button { if canCorrect { editing = s } } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                row(s)
                                if !s.voided, timed(s) == nil {
                                    Text("Can't correct: the original target is no longer available.")
                                        .font(.caption).foregroundStyle(Theme.textSecondary)
                                }
                            }
                            Spacer()
                            if canCorrect {
                                Image(systemName: "pencil").foregroundStyle(Theme.textSecondary).accessibilityLabel("Edit")
                            }
                        }
                    }
                    .foregroundStyle(.primary)
                    .accessibilityValue(s.voided ? "voided" : "")
                    .swipeActions {
                        if !s.voided {
                            Button("Void", role: .destructive) {
                                append(.setVoided(TargetEvent(targetEventId: s.eventId)))
                            }
                            if canCorrect { Button("Correct") { editing = s } }
                        }
                    }
                }
            }
            let exercises = sets.filter { !$0.voided }.map(\.exerciseName).reduce(into: [String]()) {
                if !$0.contains($1) { $0.append($1) }
            }
            if !exercises.isEmpty {
                Section("Records") {
                    ForEach(exercises, id: \.self) { name in
                        NavigationLink(name) { ExerciseRecordsView(exercise: name) }
                            .accessibilityIdentifier("recordsLink-\(name)")
                    }
                }
            }
            if !activities.isEmpty {
                Section("Activities") {
                    ForEach(activities) { a in
                        Text("\(a.kind.capitalized) · \(a.durationMinutes) min")
                            .strikethrough(a.voided)
                            .swipeActions {
                                if !a.voided {
                                    Button("Void", role: .destructive) {
                                        append(.activityVoided(TargetEvent(targetEventId: a.eventId)))
                                    }
                                }
                            }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.screenBackground)
        .navigationTitle("Session")
        .task(id: store.revision) { reload() }
        .sheet(item: $editing) { s in
            CorrectSetView(original: s, originalRPE: rpeBySet[s.eventId], originalPain: painSets.contains(s.eventId),
                           originalPlates: platesBySet[s.eventId], unit: unit, timed: timed(s) ?? false) { performed in
                append(.setCorrected(SetCorrected(targetEventId: s.eventId, performed: performed)))
            }
        }
    }

    /// "Timed" for Correct: from the stored duration, or for a skipped set
    /// (no duration) from its planned target (E3). Nil when a skipped set's
    /// planned set can no longer be found.
    private func timed(_ s: SetView) -> Bool? {
        guard s.status == SetStatus.skipped.rawValue else { return s.durationSeconds != nil }
        return SetProgress.planned(for: s.slotRef, setIndex: s.setIndex, warmUp: SetSequence.isPlannedWarmUp(s), in: plan)?.isTimed
    }

    private func row(_ s: SetView) -> some View {
        // A warm-up says so instead of "set 1" (TestFlight feedback: a warm-up
        // read as the first set).
        let position: String
        if s.kind == .warmup {
            let warmups = sets.filter { $0.kind == .warmup && $0.exerciseName == s.exerciseName }
            position = "warm-up \((warmups.firstIndex { $0.eventId == s.eventId } ?? 0) + 1)"
        } else {
            position = "set \(s.setIndex + 1)"
        }
        var parts = ["\(s.exerciseName) · \(position) ·"]
        if s.status == SetStatus.skipped.rawValue { parts.append("· skipped") }
        if let load = s.load, let w = Weight(text: load, unit: s.weightUnit) { parts.append(w.display(in: unit)) }
        if let r = s.reps { parts.append("× \(r)") }
        if let d = s.durationSeconds { parts.append("\(d) sec") }
        if let rpe = rpeBySet[s.eventId] { parts.append("· " + RepsLeft.text(rpe: rpe)) }
        if painSets.contains(s.eventId) { parts.append("· pain") }
        if let plates = platesBySet[s.eventId] { parts.append("· \(plates.summary)") }
        return Text(parts.joined(separator: " "))
            .foregroundStyle(s.kind == .warmup ? .secondary : .primary)
            .strikethrough(s.voided)
    }

    private func reload() {
        sets = (try? store.sets(in: sessionId)) ?? []
        rpeBySet = (try? store.rpe(for: sets.map(\.eventId))) ?? [:]
        painSets = (try? store.painful(sets.map(\.eventId))) ?? []
        platesBySet = ((try? store.currentPerformed(for: sets.map(\.eventId))) ?? [:]).compactMapValues(\.plates)
        activities = (try? store.activities(in: sessionId)) ?? []
        if plan.isEmpty, let session = try? Projector.session(sessionId, in: store.context) {
            var cache: [UUID: Program] = [:]
            plan = (try? SetProgress.plan(versionId: session.versionId, dayIndex: session.dayIndex, cache: &cache,
                                          in: store.context)) ?? []
        }
    }

    private func append(_ e: DiaryEvent) {
        do { try store.append(e); error = nil } catch { self.error = error.localizedDescription }
    }
}

/// Edits a logged set's values; saved as a correction event.
struct CorrectSetView: View {
    let original: SetView
    /// The set's RPE before this correction. Kept unless the lifter changes it
    /// (Effort-Aware v0: a correction used to write `rpe: nil` and erase it).
    var originalRPE: Int? = nil
    /// The set's pain flag before this correction (Effort-Aware v1 §6: kept).
    var originalPain = false
    /// Kept when the weight isn't changed; a new weight drops them.
    var originalPlates: PlateLoad? = nil
    let unit: WeightUnit
    /// Reps or seconds; decided by the caller (E3 for skipped sets).
    let timed: Bool
    var onSave: (Performed) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var weight = ""
    @State private var number = ""
    @State private var rpe: Int?
    /// The original plates, if the weight and unit are unchanged.
    private var keptPlates: PlateLoad? {
        guard let p = originalPlates, entryUnit == p.unit,
              let w = Weight(text: weight, unit: entryUnit), w.value == p.total else { return nil }
        return p
    }
    @State private var pain = false
    /// The unit the weight is typed in: the set's own unit, switchable
    /// (per-set unit, G5).
    @State private var entryUnit: WeightUnit = .kg

    /// Save rule (glance pass §7): reps or seconds must be a whole number of 0
    /// or more; a blank weight is allowed (bodyweight); a non-blank weight must
    /// parse and be finite.
    private var canSave: Bool {
        guard let n = Int(number.trimmingCharacters(in: .whitespaces)), n >= 0 else { return false }
        let w = weight.trimmingCharacters(in: .whitespaces)
        if w.isEmpty { return true }
        guard let parsed = Weight(text: w, unit: entryUnit) else { return false }
        return parsed.value.isFinite
    }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    TextField("Weight (\(entryUnit.rawValue))", text: $weight).keyboardType(.decimalPad)
                        .accessibilityIdentifier("correctWeightField")
                    Picker("Unit", selection: $entryUnit) {
                        Text("kg").tag(WeightUnit.kg)
                        Text("lb").tag(WeightUnit.lb)
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("correctUnitSwitch")
                    TextField(timed ? "Seconds" : "Reps", text: $number).keyboardType(.numberPad)
                        .accessibilityIdentifier("correctNumberField")
                    if !timed {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("More reps you could have done").font(.caption).foregroundStyle(Theme.textSecondary)
                            Picker("More reps you could have done", selection: $rpe) {
                                Text("–").tag(Int?.none)
                                ForEach(RepsLeft.choices, id: \.rpe) { Text($0.label).tag(Int?.some($0.rpe)) }
                            }
                            .pickerStyle(.segmented)
                            .accessibilityIdentifier("correctRPEPicker")
                        }
                    }
                    Toggle("Pain", isOn: $pain).accessibilityIdentifier("correctPainToggle")
                }
                .listRowBackground(Theme.card)
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Correct set")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let n = Int(number.trimmingCharacters(in: .whitespaces))
                        onSave(Performed(reps: timed ? nil : n, load: Weight(text: weight, unit: entryUnit)?.storageString,
                                         unit: entryUnit, durationSeconds: timed ? n : nil, distance: nil,
                                         rpe: timed ? nil : rpe.map(String.init), status: .done, note: original.note,
                                         pain: pain ? true : nil,
                                         plates: keptPlates))
                        dismiss()
                    }
                    .disabled(!canSave)
                    .accessibilityIdentifier("correctSaveButton")
                }
            }
            .onAppear {
                // Shown as typed, in its own unit: a correction keeps the unit
                // unless the lifter switches it.
                entryUnit = original.load == nil ? unit : original.weightUnit
                if let load = original.load, let w = Weight(text: load, unit: original.weightUnit) {
                    weight = w.storageString
                }
                number = (timed ? original.durationSeconds : original.reps).map(String.init) ?? ""
                rpe = originalRPE
                pain = originalPain
            }
        }
    }
}
