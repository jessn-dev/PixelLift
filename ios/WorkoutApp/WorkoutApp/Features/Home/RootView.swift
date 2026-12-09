import SwiftUI

extension EnvironmentValues {
    /// Bottom space scrolling screens leave so their last item ends above the
    /// floating tab bar.
    @Entry var floatingBarInset: CGFloat = 0
}

/// Home / History / + / Programs / More (JBN-decision, 2026-12-01).
enum AppTab: Hashable {
    case home, history, programs, more
}

/// The app shell: four screens and a floating tab bar with a centre **+**
/// that starts a free session, logs an activity or imports a program.
struct RootView: View {
    @Environment(ImportCoordinator.self) private var importer
    @Environment(AuthState.self) private var auth
    @State private var tab: AppTab = .home
    @State private var showActions = false
    /// The action picked in the + sheet, run once the sheet has closed.
    @State private var pendingAction: HomeAction?
    /// Measured height of the + sheet's content, for its detent.
    @State private var actionsHeight: CGFloat = 400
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
                FloatingTabBar(tab: $tab) { showActions = true }
                    .padding(.horizontal, Theme.gutter)
                    .padding(.bottom, 4)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { tabBarHeight = $0 }
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: showTabBar)
        // Leaving More after a deletion finished there (behind a pushed screen
        // or its alert) signs out too: the change below fired while on More.
        .onChange(of: tab) {
            showTabBar = true
            if auth.signOutAfterDeletion, tab != .more { Task { await auth.signOut() } }
        }
        // Deleted while More was left: its "Account deleted" alert is gone with
        // it, so sign out now. On More the alert closing signs out.
        .onChange(of: auth.signOutAfterDeletion) { _, pending in
            if pending, tab != .more { Task { await auth.signOut() } }
        }
        // An import started elsewhere (Programs) opens its review on Home.
        .onChange(of: importer.openDraftId) { _, id in if id != nil { tab = .home } }
        // Import failures are shown on Home too.
        .onChange(of: importer.failure?.id) { _, id in if id != nil { tab = .home } }
        .preferredColorScheme(.dark)
        .tint(Theme.accent)
        // The + menu: a bottom sheet sized to its rows. Swipe down or tap
        // outside to close. Large text sizes get the full-height sheet,
        // which scrolls.
        .sheet(isPresented: $showActions, onDismiss: {
            if let action = pendingAction { go(action) }
            pendingAction = nil
        }) {
            ScrollView {
                StartActionsSheet { pendingAction = $0 }
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { actionsHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .presentationDetents(actionsHeight > 560 ? [.large] : [.height(actionsHeight)])
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(Theme.corner)
            .presentationBackground(Theme.background)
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

    private func go(_ action: HomeAction) {
        tab = .home
        homeAction = action
    }
}

enum HomeAction: Equatable {
    case startNext, startFree, logActivity, importProgram, importText, importPhoto
}

/// Home, History, +, Programs, More. Profile, backup and settings live in
/// More (JBN-decision, 2026-12-01).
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
