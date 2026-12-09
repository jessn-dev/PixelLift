import PhotosUI
import SwiftData
import SwiftUI
import WorkoutCore

/// Home (design entry #58, visual design): greeting, weekly rings, this week's
/// quota, the next day with Start / Skip / Pick, and recent sessions.
enum HomeRoute: Hashable {
    case session(UUID)
    case review(UUID)
    case program
    /// On the path (not inline links) so Home's recompute pause covers them;
    /// `SessionDetailView` can Void and Correct.
    case history
    case sessionDetail(UUID)
    /// An exercise's records and estimated 1RM (featured lifts).
    case exercise(String)
}

struct HomeView: View {
    @Binding var action: HomeAction?
    /// The floating tab bar is shown only on the Home root, so it never covers
    /// a pushed screen's bottom buttons (Save program, Finish session).
    @Binding var showTabBar: Bool
    @Environment(EventStore.self) private var store
    @Environment(AuthState.self) private var auth
    @Environment(ImportCoordinator.self) private var importer
    @Environment(\.floatingBarInset) private var barInset
    @Environment(\.scenePhase) private var scenePhase
    @State private var drafts: [ImportDraftFile] = []
    @State private var showPicker = false
    @State private var showTextImport = false
    @State private var showPhotoPicker = false
    @State private var photoItem: PhotosPickerItem?
    @State private var version: VersionView?
    @State private var rotation = Rotation()
    @State private var openSession: SessionView?
    @State private var focus = HomeFocus.noProgram
    @State private var lastLoadedRevision = -1
    /// The time of the last reload; the header reads it, so a reload at
    /// midnight or on return always redraws the date and greeting.
    @State private var now = Date()
    /// The date changed or the app came back while a pushed screen covered
    /// Home: reload when it returns.
    @State private var dateChangedWhileCovered = false
    @State private var stats = WeekStats()
    @State private var xp = XPPreview.level(for: 0)
    @State private var recent: [SessionView] = []
    /// Working sets per day this week, Monday first (the This Week bars).
    @State private var weekBars: [WeekBar] = []
    /// The three featured lifts (2026-12-01): name and estimated 1RM history.
    @State private var featured: [FeaturedLift] = []
    @State private var liftChoices: [String] = []
    @State private var showLiftPicker = false
    /// Training days this month, from the workout records.
    @State private var trainingDaysThisMonth = 0
    @AppStorage(UnitSetting.key) private var homeUnitRaw = UnitSetting.regionDefault.rawValue
    @State private var path: [HomeRoute] = []
    @State private var error: String?
    @State private var showActivity = false
    @State private var loading = false

    private var nextDay: Int? { version.flatMap { rotation.next(dayCount: $0.dayLabels.count) } }
    private var openSessionId: UUID? { openSession?.sessionId }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.gutter) {
                    header
                    if let error {
                        Text(error).foregroundStyle(Theme.red).glassCard()
                    }
                    focusCard
                    if openSession == nil, let version, let day = nextDay {
                        nextCard(day: day, version: version)
                    } else if version == nil {
                        noProgramCard
                    }
                    if !drafts.isEmpty { draftsCard }
                    ringsCard
                    if !featured.isEmpty { featuredCard }
                    weekCard
                    recentCard
                }
                .padding(.horizontal, Theme.gutter)
                .padding(.bottom, Theme.gutter)
            }
            .scrollIndicators(.hidden)
            .contentMargins(.bottom, barInset, for: .scrollContent)
            .background(Theme.screenBackground)
            .navigationDestination(for: HomeRoute.self) { route in
                switch route {
                case .session(let id): SessionScreen(sessionId: id)
                case .review(let id): ReviewView(draftId: id) { path.removeAll(); reload() }
                case .program: ProgramDetailView()
                case .history: HistoryView()
                case .sessionDetail(let id): SessionDetailView(sessionId: id)
                case .exercise(let name): ExerciseRecordsView(exercise: name)
                }
            }
            .fileImporter(isPresented: $showPicker, allowedContentTypes: ImportCoordinator.pickerTypes) { result in
                if case .success(let url) = result { Task { await importer.importFile(at: url) } }
            }
            // `initial`: an import started on another tab (Programs) opens
            // its review here when Home appears.
            .onChange(of: importer.openDraftId, initial: true) {
                if let id = importer.openDraftId {
                    importer.openDraftId = nil
                    path = [.review(id)]
                }
            }
            .sheet(isPresented: $showTextImport) { ImportTextView() }
            .photosPicker(isPresented: $showPhotoPicker, selection: $photoItem, matching: .images)
            .onChange(of: photoItem) {
                guard let item = photoItem else { return }
                photoItem = nil
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self) { await importer.importPhoto(data) }
                }
            }
            .sheet(item: Binding(get: { importer.failure }, set: { importer.failure = $0 })) { f in
                ImportFailureView(failure: f)
            }
            .sheet(isPresented: $showActivity) {
                AddActivityView { kind, minutes, note in quickActivity(kind: kind, minutes: minutes, note: note) }
            }
            // Recompute pause (glance pass §5): skip while a pushed screen
            // covers Home; reload once on return if anything changed.
            .task(id: store.revision) { if path.isEmpty { reload() } }
            // The week, the greeting and the next day depend on the date: reload
            // on coming back to the app and at midnight, not only on a diary change.
            .onChange(of: scenePhase) { if scenePhase == .active { dateMayHaveChanged() } }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in dateMayHaveChanged() }
            // `initial`: a + sheet action picked on another tab creates Home with
            // the action already set, so a plain onChange never fires.
            .onChange(of: action, initial: true) { handle(action) }
            .onChange(of: path) {
                showTabBar = path.isEmpty
                if path.isEmpty, store.revision != lastLoadedRevision || dateChangedWhileCovered { reload() }
            }
        }
    }

    // MARK: - Sections

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(now, format: .dateTime.weekday(.wide).day().month(.wide))
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
            Text(Greeting.text(name: auth.name, hour: Calendar.current.component(.hour, from: now)))
                .font(.title.bold())
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .accessibilityIdentifier("homeGreeting")
            // The daily fitness message (2026-12-02; wired 2026-12-04). Same all
            // day, changes at local midnight.
            Text(Greeting.dailyMessage())
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("homeDailyMessage")
        }
        .padding(.top, 12)
    }

    private var rings: [RingValue] {
        [
            RingValue(id: "gym", label: "Workouts", symbol: "flame.fill", color: Theme.red,
                      value: stats.gymSessions, goal: stats.plannedGymDays),
            RingValue(id: "sets", label: "Sets today", symbol: "figure.strengthtraining.traditional", color: Theme.orange,
                      value: stats.setsToday, goal: stats.plannedSetsToday),
            RingValue(id: "activity", label: "Activity", symbol: "figure.walk", color: Theme.blue,
                      value: stats.activityMinutes, goal: stats.activityGoal, unit: "min"),
        ]
    }

    private var ringsCard: some View {
        HStack(spacing: Theme.gutter) {
            RingsView(rings: rings)
                .frame(width: 150, height: 150)
            VStack(alignment: .leading, spacing: 12) {
                ForEach(rings) { ring in
                    RingLegend(ring: ring)
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier(ring.id == "sets" ? "setsTodayRing" : "ring-\(ring.id)")
                        .accessibilityValue("\(ring.value)")
                }
                XPLegend(result: xp)
            }
        }
        .glassCard()
    }

    /// The first card (glance pass §5): the open workout, or today's
    /// completed workout. Hidden when the Next card comes first.
    @ViewBuilder
    private var focusCard: some View {
        switch focus {
        case let .active(title, cycle, dayNumber, done, total):
            let parts = [title, cycle.map { "Cycle \($0)" }, dayNumber.map { "Day \($0)" },
                         "\(done) of \(total) sets logged"].compactMap { $0 }
            resumeCard(parts.joined(separator: " · "), title: title,
                       detail: [cycle.map { "Cycle \($0)" }, dayNumber.map { "Day \($0)" }].compactMap { $0 }
                           .joined(separator: " · "),
                       done: done, total: total)
        case .activeFree:
            resumeCard("Free session", title: "Free session", detail: nil, done: nil, total: nil)
        case let .completedToday(title, done, total, skipped):
            VStack(alignment: .leading, spacing: 8) {
                Text("Today's completed workout").font(.headline)
                Text("\(title) · \(done) of \(total) sets logged" + (skipped > 0 ? " · \(skipped) skipped" : ""))
                    .foregroundStyle(Theme.textSecondary)
                    .accessibilityIdentifier("focusCard")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard()
        case .next, .noProgram:
            EmptyView()
        }
    }

    /// The Today card (redesign 2026-12-01): the open workout, its progress,
    /// and the one obvious next action.
    private func resumeCard(_ line: String, title: String, detail: String?, done: Int?, total: Int?) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                // VoiceOver reads the whole line once, from the title.
                Text(title).font(.title3.bold())
                    .accessibilityLabel(line)
                    .accessibilityIdentifier("focusCard")
                if let detail, !detail.isEmpty {
                    Text(detail).foregroundStyle(Theme.textSecondary).accessibilityHidden(true)
                }
            }
            if let done, let total, total > 0 {
                VStack(alignment: .leading, spacing: 6) {
                    Text("\(done) of \(total) sets").font(.subheadline.weight(.semibold)).accessibilityHidden(true)
                    ProgressView(value: Double(min(done, total)), total: Double(total)).tint(Theme.accent)
                }
            }
            Button("Resume workout") { if let id = openSessionId { path.append(.session(id)) } }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("resumeButton")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard()
    }

    private func nextCard(day: Int, version: VersionView) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            CardHeader(title: "Next in your program") {
                NavigationLink(value: HomeRoute.program) {
                    Text("Program").font(.subheadline)
                }
                .accessibilityIdentifier("programLink")
            }
            // The sheet's full day label: the heading frames a weekday as part
            // of the program's name, not a due date (E5).
            Text(version.dayLabels[day])
                .font(.title3.bold())
                .accessibilityIdentifier("nextDayLabel")
            Text("Cycle \(rotation.week) · Day \(day + 1)")
                .foregroundStyle(Theme.textSecondary)
            Button("Start") { start(day: day, version: version) }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("startButton")
            HStack(spacing: 10) {
                Button("Skip day") { skip(day: day, version: version) }
                    .buttonStyle(SecondaryButtonStyle())
                Menu {
                    ForEach(version.dayLabels.indices, id: \.self) { i in
                        Button("Day \(i + 1) – \(version.dayLabels[i])") { pick(i, version: version) }
                    }
                } label: {
                    Text("Pick another day")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Theme.raised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
        }
        .glassCard()
    }

    private var noProgramCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardHeader(title: "No program yet")
            Text("Import your program from a spreadsheet, CSV, PDF or photo, or paste its text or a link. You can also open a file from Mail or Files with \"Open in\".")
                .foregroundStyle(Theme.textSecondary)
            Button(importer.busy ? "Reading…" : "Import program") { showPicker = true }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(importer.busy)
                .accessibilityIdentifier("importButton")
            HStack(spacing: 10) {
                Button("Text or link") { showTextImport = true }
                    .buttonStyle(SecondaryButtonStyle())
                    .accessibilityIdentifier("importTextButton")
                Button("Photo") { showPhotoPicker = true }
                    .buttonStyle(SecondaryButtonStyle())
                    .accessibilityIdentifier("importPhotoButton")
            }
            .disabled(importer.busy)
            #if DEBUG
            Button(loading ? "Loading…" : "Load my program (debug)") { loadFixture() }
                .buttonStyle(SecondaryButtonStyle())
                .disabled(loading)
                .accessibilityIdentifier("loadFixtureButton")
            #endif
        }
        .glassCard()
    }

    private var draftsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardHeader(title: "Unfinished imports")
            ForEach(drafts) { d in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(d.fileName).lineLimit(1)
                        Text(d.updatedAt, format: .dateTime.day().month(.abbreviated).hour().minute())
                            .font(.caption).foregroundStyle(Theme.textSecondary)
                    }
                    Spacer()
                    Button("Discard") {
                        importer.discard(d)
                        drafts = importer.drafts.list()
                    }
                    .foregroundStyle(Theme.red)
                    Button("Resume") { path.append(.review(d.draftId)) }
                        .buttonStyle(.borderedProminent)
                }
            }
        }
        .glassCard()
    }

    /// The weekly quota: gym sessions this week out of planned gym days.
    /// Three featured lifts with their estimated 1RM and 3-month change
    /// (JBN-decision, 2026-12-01: customizable). Tap one for its history.
    private var featuredCard: some View {
        let unit = WeightUnit(rawValue: homeUnitRaw) ?? .kg
        return VStack(alignment: .leading, spacing: 12) {
            CardHeader(title: "Strength") {
                Button("Edit") { showLiftPicker = true }
                    .font(.subheadline)
                    .accessibilityIdentifier("editFeaturedLifts")
            }
            ForEach(featured) { lift in
                Button { path.append(.exercise(lift.name)) } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(lift.name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                            Text("Estimated 1RM").font(.caption).foregroundStyle(Theme.textSecondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text(lift.points.last.map { Strength.display($0.kilograms, in: unit) } ?? "-")
                                .font(.headline.monospacedDigit())
                                .foregroundStyle(Theme.textPrimary)
                            if let change = Strength.change(lift.points, since: Date().addingTimeInterval(-90 * 86_400)) {
                                Text(String(format: "%+.0f%%", change * 100))
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(change >= 0 ? Theme.green : Theme.orange)
                            }
                        }
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.textSecondary)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("featuredLift-\(lift.name)")
            }
        }
        .glassCard()
        .sheet(isPresented: $showLiftPicker) {
            LiftPicker(choices: liftChoices, selected: featured.map(\.name)) { names in
                FeaturedLifts().set(names)
                reload()
            }
        }
    }

    private var weekCard: some View {
        let goal = max(stats.plannedGymDays, 1)
        let left = max(0, stats.plannedGymDays - stats.gymSessions)
        return VStack(alignment: .leading, spacing: 12) {
            CardHeader(title: "This week")
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text("\(stats.gymSessions)").font(.title.bold().monospacedDigit())
                Text("/ \(stats.plannedGymDays) workouts").foregroundStyle(Theme.textSecondary)
            }
            ProgressView(value: Double(min(stats.gymSessions, goal)), total: Double(goal))
                .tint(Theme.accent)
            WeekBarsView(bars: weekBars)
            Text(trainingDaysThisMonth == 1 ? "1 training day this month" : "\(trainingDaysThisMonth) training days this month")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.textSecondary)
                .accessibilityIdentifier("homeTrainingDays")
            Text(stats.plannedGymDays == 0 ? "Load a program to set your week."
                 : left == 0 ? "Week done. Nice work." : "\(left) more to reach this week's plan.")
                .font(.footnote)
                .foregroundStyle(Theme.textSecondary)
        }
        .glassCard()
    }

    private var recentCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            CardHeader(title: "Recent sessions") {
                NavigationLink("All", value: HomeRoute.history).font(.subheadline)
            }
            if recent.isEmpty {
                Text("No sessions yet.").foregroundStyle(Theme.textSecondary)
            }
            ForEach(recent) { s in
                NavigationLink(value: HomeRoute.sessionDetail(s.sessionId)) {
                    HStack(spacing: 12) {
                        Image(systemName: s.isFree ? "figure.mixed.cardio" : "flame.fill")
                            .foregroundStyle(s.isFree ? Theme.blue : Theme.red)
                            .frame(width: 40, height: 40)
                            .background(Theme.raised, in: Circle())
                        VStack(alignment: .leading, spacing: 2) {
                            Text(s.dayLabel ?? "Free session").lineLimit(1)
                            Text(s.startedAt, format: .dateTime.day().month(.abbreviated).hour().minute())
                                .font(.caption)
                                .foregroundStyle(Theme.textSecondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.textSecondary)
                    }
                }
                .foregroundStyle(Theme.textPrimary)
            }
        }
        .glassCard()
    }

    // MARK: - Data and actions

    private func reload() {
        now = Date()
        dateChangedWhileCovered = false
        do {
            rotation = try store.rotation()
            version = try store.activeVersion()
            openSession = try store.openSession()
            stats = try WeekStats.compute(store: store, nextDay: nextDay)
            focus = try computeFocus()
            xp = try XPPreview.compute(store: store)
            weekBars = try WeekBar.thisWeek(store: store)
            let allSets = try store.context.fetch(FetchDescriptor<SetView>()).filter { !$0.voided }
            featured = FeaturedLifts().names(sets: allSets)
                .map { FeaturedLift(name: $0, points: Strength.history(exercise: $0, sets: allSets)) }
            liftChoices = Strength.exercisesByUse(allSets)
            let calendar = Calendar.current
            trainingDaysThisMonth = Set(allSets.filter { calendar.isDate($0.loggedAt, equalTo: Date(), toGranularity: .month) }
                .map { calendar.startOfDay(for: $0.loggedAt) }).count
            var d = FetchDescriptor<SessionView>(sortBy: [SortDescriptor(\.startedAt, order: .reverse)])
            d.fetchLimit = 3
            recent = try store.context.fetch(d)
            drafts = importer.drafts.list()
            lastLoadedRevision = store.revision
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// "Today" is `[start of day, start of next day)` in the calendar
    /// `WeekStats` uses.
    private func computeFocus(now: Date = Date()) throws -> HomeFocus {
        let cal = Calendar.current
        let dayStart = cal.startOfDay(for: now)
        let nextDayStart = cal.date(byAdding: .day, value: 1, to: dayStart) ?? dayStart.addingTimeInterval(86_400)
        var d = FetchDescriptor<SessionView>(
            predicate: #Predicate { $0.startedAt >= dayStart && $0.startedAt < nextDayStart && $0.finishedAt != nil
                && $0.dayIndex != nil },
            sortBy: [SortDescriptor(\.startedAt, order: .reverse)])
        d.fetchLimit = 1
        let latestFinished = try store.context.fetch(d).first
        var cache: [UUID: Program] = [:]
        func progress(_ s: SessionView) -> (done: Int, skipped: Int, total: Int) {
            let plan = (try? SetProgress.plan(versionId: s.versionId, dayIndex: s.dayIndex, cache: &cache,
                                              in: store.context)) ?? []
            return SetProgress.progress(plan: plan, logged: (try? store.sets(in: s.sessionId)) ?? [])
        }
        return HomeFocus.compute(openSession: openSession, latestFinishedProgramSession: latestFinished,
                                 dayStart: dayStart, nextDayStart: nextDayStart, progress: progress,
                                 hasActiveVersion: version != nil)
    }

    private func handle(_ action: HomeAction?) {
        guard let action else { return }
        self.action = nil
        // Picked on another tab: this Home was just created and its first
        // load (`.task`) hasn't run, so the open session and program would
        // read as none, and Start would open a second session.
        if store.revision != lastLoadedRevision { reload() }
        switch action {
        case .startNext:
            if let id = openSessionId { path.append(.session(id)) }
            else if let version, let day = nextDay { start(day: day, version: version) }
            else { error = "Load a program first, or start a free session." }
        case .startFree:
            if let id = openSessionId { path.append(.session(id)) } else { startFree() }
        case .logActivity:
            showActivity = true
        case .importProgram:
            showPicker = true
        case .importText:
            showTextImport = true
        case .importPhoto:
            showPhotoPicker = true
        }
    }

    /// Coming back to the app or midnight: reload now, or when the pushed
    /// screen covering Home closes.
    private func dateMayHaveChanged() {
        if path.isEmpty { reload() } else { dateChangedWhileCovered = true }
    }

    private func run(_ body: () throws -> Void) {
        do {
            try body()
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func start(day: Int, version: VersionView) {
        let id = UUIDv7.make()
        run {
            try store.append(.sessionStarted(SessionStarted(sessionId: id, versionId: version.versionId,
                                                            dayIndex: day, week: rotation.week)))
            path.append(.session(id))
        }
    }

    /// A free session is written to the diary only when its first set or
    /// activity is logged, so an empty one is never saved (JBN-decision,
    /// 2026-11-30). The session screen writes `SessionStarted` then.
    private func startFree() {
        path.append(.session(UUIDv7.make()))
    }

    private func skip(day: Int, version: VersionView) {
        run { try store.append(.daySkipped(DaySkipped(versionId: version.versionId, dayIndex: day, week: rotation.week))) }
    }

    private func pick(_ day: Int, version: VersionView) {
        run { try store.append(.dayPicked(DayPicked(versionId: version.versionId, dayIndex: day))) }
    }

    /// A7: a quick-logged activity is a free session around it, in one batch.
    private func quickActivity(kind: ActivityKind, minutes: Int, note: String?) {
        let session = UUIDv7.make()
        run {
            try store.append([
                .sessionStarted(SessionStarted(sessionId: session, versionId: nil, dayIndex: nil, week: nil)),
                .activityLogged(ActivityLogged(activityId: UUIDv7.make(), sessionId: session, kind: kind,
                                               durationMinutes: minutes, note: note)),
                .sessionFinished(SessionFinished(sessionId: session)),
            ])
        }
    }

    private func loadFixture() {
        loading = true
        Task {
            do {
                try await DebugFixtureLoader.load(into: store)
                error = nil
            } catch {
                self.error = error.localizedDescription
            }
            loading = false
        }
    }
}

/// The fourth item under the rings: level and XP (preview rules).
struct XPLegend: View {
    let result: XPPreview.Result

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles").foregroundStyle(Theme.green)
                Text("Level \(result.level)").foregroundStyle(Theme.textSecondary)
                Text("preview")
                    .font(.caption2.weight(.semibold))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Theme.green.opacity(0.18), in: Capsule())
            }
            .font(.subheadline)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text("\(result.intoLevel)").font(.title2.bold().monospacedDigit())
                Text("/\(result.levelCost) XP").font(.caption).foregroundStyle(Theme.textSecondary)
            }
            ProgressView(value: Double(result.intoLevel), total: Double(result.levelCost))
                .tint(Theme.green)
                .frame(maxWidth: 120)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("xpLegend")
    }
}

/// Shown when an import fails (Technical Plan error table).
struct ImportFailureView: View {
    let failure: ImportCoordinator.Failure
    @Environment(\.dismiss) private var dismiss
    @State private var showDiagnostics = false

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: Theme.gutter) {
                Label(failure.error.message, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(Theme.orange)
                    .glassCard()
                if failure.error.offerDiagnostics && !failure.bytes.isEmpty {
                    Button("Export diagnostics") { showDiagnostics = true }
                        .buttonStyle(SecondaryButtonStyle())
                }
                Spacer()
            }
            .padding(Theme.gutter)
            .background(Theme.screenBackground)
            .navigationTitle(failure.fileName)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("OK") { dismiss() } } }
            .sheet(isPresented: $showDiagnostics) {
                DiagnosticsExportView(fileName: failure.fileName, bytes: failure.bytes, sheets: nil)
            }
        }
        .preferredColorScheme(.dark)
    }
}

/// One day of the This Week bars.
struct WeekBar: Identifiable, Equatable {
    let id: Int
    let label: String
    let sets: Int
    let isToday: Bool

    /// Working sets (`SetProgress.isWorking`: done, not warm-ups, not skipped,
    /// not voided) per day of the current week, Monday first. The week is
    /// `WeekStats`' one definition, and each set falls on the date of the
    /// place it was logged (Q-G8). Before 2026-12-04 the bars used their own
    /// ISO week and counted skipped sets.
    static func thisWeek(store: EventStore, now: Date = Date(), timeZone: TimeZone = .current) throws -> [WeekBar] {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = timeZone
        let week = WeekStats.weekInterval(containing: now, timeZone: timeZone)
        let (start, end) = EntryZones.window(around: now, timeZone: timeZone)
        let zones = try EntryZones(store.context, from: start, to: end, fallback: timeZone)
        let sets = try store.context.fetch(FetchDescriptor<SetView>(
            predicate: #Predicate { $0.loggedAt >= start && $0.loggedAt < end && $0.voided == false }))
            .filter(SetProgress.isWorking)
        let perDay = Dictionary(grouping: sets) { WeekStats.localDay($0.loggedAt, timeZone: zones.zone(event: $0.eventId)) }
            .mapValues(\.count)
        let today = WeekStats.localDay(now, timeZone: timeZone)
        let formatter = DateFormatter()
        formatter.timeZone = timeZone
        formatter.setLocalizedDateFormatFromTemplate("EEE")
        return (0..<7).compactMap { i in
            guard let day = calendar.date(byAdding: .day, value: i, to: week.start) else { return nil }
            let local = WeekStats.localDay(day, timeZone: timeZone)
            return WeekBar(id: i, label: formatter.string(from: day), sets: perDay[local] ?? 0, isToday: local == today)
        }
    }
}

/// Bars for sets per day this week; today's label is highlighted.
struct WeekBarsView: View {
    let bars: [WeekBar]

    var body: some View {
        let top = max(bars.map(\.sets).max() ?? 0, 1)
        HStack(alignment: .bottom, spacing: 8) {
            ForEach(bars) { bar in
                VStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(bar.sets > 0 ? Theme.accent : Theme.raised)
                        .frame(height: max(6, 72 * CGFloat(bar.sets) / CGFloat(top)))
                    Text(bar.label)
                        .font(.caption2.weight(bar.isToday ? .bold : .regular))
                        .foregroundStyle(bar.isToday ? Theme.textPrimary : Theme.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(bar.label): \(bar.sets) sets")
            }
        }
        .frame(height: 96, alignment: .bottom)
        .accessibilityIdentifier("weekBars")
    }
}

/// A featured lift on Home.
struct FeaturedLift: Identifiable {
    var id: String { name }
    let name: String
    let points: [Strength.Point]
}

/// Choose up to three lifts to feature on Home.
struct LiftPicker: View {
    let choices: [String]
    @State private var selected: [String]
    var onSave: ([String]) -> Void
    @Environment(\.dismiss) private var dismiss

    init(choices: [String], selected: [String], onSave: @escaping ([String]) -> Void) {
        self.choices = choices
        _selected = State(initialValue: selected)
        self.onSave = onSave
    }

    var body: some View {
        NavigationStack {
            List(choices, id: \.self) { name in
                let on = selected.contains(name)
                Button {
                    if on { selected.removeAll { $0 == name } } else if selected.count < 3 { selected.append(name) }
                } label: {
                    HStack {
                        Text(name).foregroundStyle(Theme.textPrimary)
                        Spacer()
                        if on { Image(systemName: "checkmark").foregroundStyle(Theme.accent) }
                    }
                }
                .disabled(!on && selected.count >= 3)
                .listRowBackground(Theme.card)
            }
            .scrollContentBackground(.hidden)
            .background(Theme.screenBackground)
            .navigationTitle("Featured lifts (\(selected.count) of 3)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { onSave(selected); dismiss() }.disabled(selected.isEmpty)
                }
            }
        }
    }
}
