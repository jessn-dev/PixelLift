import SwiftUI

extension EnvironmentValues {
    /// Bottom space scrolling screens leave so their last item ends above the
    /// floating tab bar.
    @Entry var floatingBarInset: CGFloat = 0
}

/// Home / History / + / Programs / More (author's decision, 2026-12-01).
enum AppTab: Hashable {
    case home, history, programs, more
}

/// The app shell: three screens and a floating tab bar with a centre **+**
/// that starts the next day, a free session or an activity.
struct RootView: View {
    @Environment(ImportCoordinator.self) private var importer
    @Environment(EventStore.self) private var store
    @Environment(AuthState.self) private var auth
    @State private var tab: AppTab = .home
    /// The "+" dialog's first item (glance pass §5).
    @State private var startLabel = "Start next day"
    @State private var showActions = false
    @State private var homeAction: HomeAction?
    @State private var showTabBar = true
    /// Measured height of the floating tab bar, so scroll content can end above it.
    @State private var tabBarHeight: CGFloat = 90

    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch tab {
                case .home: HomeView(action: $homeAction, showTabBar: $showTabBar)
                case .history: NavigationStack { HistoryView() }
                case .programs: NavigationStack { ProgramsView() }
                case .more: NavigationStack { SettingsView() }
                }
            }
            .environment(\.floatingBarInset, showTabBar ? tabBarHeight + 12 : 0)

            if showTabBar {
                FloatingTabBar(tab: $tab) {
                    startLabel = Self.startLabel(for: try? store.openSession())
                    showActions = true
                }
                    .padding(.horizontal, Theme.gutter)
                    .padding(.bottom, 4)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { tabBarHeight = $0 }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: showTabBar)
        .onChange(of: tab) { showTabBar = true }
        // An import started elsewhere (Programs) opens its review on Home.
        .onChange(of: importer.openDraftId) { _, id in if id != nil { tab = .home } }
        // Import failures are shown on Home too.
        .onChange(of: importer.failure?.id) { _, id in if id != nil { tab = .home } }
        .preferredColorScheme(.dark)
        .tint(Theme.accent)
        .confirmationDialog("Start", isPresented: $showActions, titleVisibility: .hidden) {
            Button(startLabel) { go(.startNext) }
            Button("Start free session") { go(.startFree) }
            Button("Log activity") { go(.logActivity) }
            Button("Import program") { go(.importProgram) }
            Button("Import text or link") { go(.importText) }
            Button("Import from photo") { go(.importPhoto) }
        }
        // "Open in" from Mail, Messages or Files.
        .onOpenURL { url in
            tab = .home
            Task { await importer.importFile(at: url) }
        }
        .task {
            importer.cleanup()
            #if DEBUG
            // UI tests: import a bundled file through the real flow.
            let args = ProcessInfo.processInfo.arguments
            if let i = args.firstIndex(of: "-debug-import"), i + 1 < args.count,
               let url = Bundle.main.url(forResource: args[i + 1], withExtension: "xlsx") {
                await importer.importFile(at: url)
            }
            #endif
        }
    }

    /// "Resume Full Body A" while a program session is open (title only,
    /// E5), "Resume free session" for a free one, else "Start next day".
    static func startLabel(for open: SessionView?) -> String {
        guard let open else { return "Start next day" }
        if open.isFree { return "Resume free session" }
        return "Resume \(DayLabel.title(open.dayLabel ?? "Workout"))"
    }

    private func go(_ action: HomeAction) {
        tab = .home
        homeAction = action
    }
}

enum HomeAction: Equatable {
    case startNext, startFree, logActivity, importProgram, importText, importPhoto
}

/// Home, History, +, Programs, More. Profile, backup and settings live in
/// More (author's decision, 2026-12-01).
struct FloatingTabBar: View {
    @Binding var tab: AppTab
    var onPlus: () -> Void

    var body: some View {
        HStack {
            item(.home, "house.fill", "Home")
            item(.history, "chart.bar.fill", "History")
            Button(action: onPlus) {
                Image(systemName: "plus")
                    .font(.title2.bold())
                    .foregroundStyle(Theme.onFill)
                    .frame(width: 58, height: 58)
                    .background(Theme.accent, in: Circle())
                    .shadow(color: Theme.accent.opacity(0.5), radius: 10)
            }
            .frame(maxWidth: .infinity)
            .accessibilityLabel("Start")
            .accessibilityIdentifier("plusButton")
            item(.programs, "list.bullet.rectangle.fill", "Programs")
            item(.more, "ellipsis.circle.fill", "More")
        }
        .padding(.vertical, 8)
        .glassCard(padding: 6)
    }

    private func item(_ value: AppTab, _ symbol: String, _ title: String) -> some View {
        Button {
            tab = value
        } label: {
            VStack(spacing: 4) {
                Image(systemName: symbol).font(.title3)
                Text(title).font(.caption2.weight(.medium))
            }
            .foregroundStyle(tab == value ? Theme.accent : Theme.textSecondary)
            .frame(maxWidth: .infinity, minHeight: 50)
        }
        .accessibilityIdentifier("tab-\(title)")
    }
}
