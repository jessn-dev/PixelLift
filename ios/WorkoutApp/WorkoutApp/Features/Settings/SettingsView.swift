import SwiftUI
import UniformTypeIdentifiers

/// Settings (design entry #68): units, export, restore, versions, debug.
struct SettingsView: View {
    @Environment(EventStore.self) private var store
    @Environment(DiaryCheckStatus.self) private var diaryCheck
    @Environment(\.floatingBarInset) private var barInset
    @AppStorage(UnitSetting.key) private var unitRaw = UnitSetting.regionDefault.rawValue
    @AppStorage(ActivityGoal.key) private var activityGoal = ActivityGoal.defaultMinutes
    @State private var exportURL: URL?
    @Environment(AuthState.self) private var auth
    @Environment(BackupController.self) private var backup
    @State private var downloading = false
    @State private var showSignIn = false
    @State private var showRestorePicker = false
    @State private var pendingRestore: DiaryFile?
    @State private var confirmText = ""
    @State private var message: String?
    @State private var storeEmpty = true
    @State private var hasUnknown = false
    @State private var confirmRebuild = false

    private var appVersion: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return "\(v) (\(b))"
    }

    /// Settings › Data status line (glance pass §8 and §6 wording).
    private var checkStatusText: String {
        switch diaryCheck.state {
        case .idle: return "Not checked yet."
        case .checking: return "Checking…"
        case let .consistent(count, _, date):
            guard diaryCheck.isCurrent(storeRevision: store.revision) else { return "Out of date: run again." }
            return "Match · \(count) sets · \(date.formatted(date: .omitted, time: .shortened))"
        case let .mismatch(missing, extra, _, date):
            let stale = diaryCheck.isCurrent(storeRevision: store.revision) ? "" : " Out of date: run again."
            return "Diary and screens disagree: \(missing) missing from screens, \(extra) extra on screens "
                + "(\(date.formatted(date: .omitted, time: .shortened))).\(stale)"
        case let .failed(code, _):
            return "Check failed (error \(code.domain) \(code.code))."
        }
    }

    private var checkStatusColor: Color {
        switch diaryCheck.state {
        case .mismatch: Theme.red
        case .consistent: diaryCheck.isCurrent(storeRevision: store.revision) ? Theme.green : .secondary
        default: .secondary
        }
    }

    private var rebuildMessage: String {
        guard diaryCheck.hasMismatch else { return "Rebuild the screens from the diary? Your diary is not changed." }
        if let e = diaryCheck.reportError {
            return "The mismatch report could not be saved (error \(e.domain) \(e.code)). Export the diary before rebuilding?"
        }
        return "A mismatch report was saved. Rebuild the screens from the diary? Your diary is not changed."
    }

    var body: some View {
        Form {
            Group {
            if let message { Section { Text(message) } }
            if hasUnknown {
                Section { Text("Some entries come from a newer version of the app.").foregroundStyle(.orange) }
            }
            Section("Account") {
                if auth.isSignedIn {
                    // More (2026-12-01): Profile and backup are reached here.
                    NavigationLink { ProfileView() } label: {
                        Label("Profile and backup", systemImage: "person.crop.circle.fill")
                    }
                    .accessibilityIdentifier("profileLink")
                    LabeledContent("Signed in with Apple",
                                   value: auth.name ?? auth.email.map(ProfileView.displayEmail) ?? "Email hidden")
                    LogOutButton()
                    DeleteAccountButton()
                } else {
                    Button("Sign in with Apple") { showSignIn = true }
                        .accessibilityIdentifier("settingsSignIn")
                }
            }
            Section("Units") {
                Picker("Weight", selection: $unitRaw) {
                    Text("kg").tag(WeightUnit.kg.rawValue)
                    Text("lb").tag(WeightUnit.lb.rawValue)
                }
                .pickerStyle(.segmented)
            }
            Section {
                Stepper("Weekly activity goal: \(activityGoal) min", value: $activityGoal, in: ActivityGoal.range, step: 10)
            } header: {
                Text("Activity")
            } footer: {
                Text("Cardio and recovery minutes per week. Default 60, which matches two recovery walks.")
            }
            Section("My data") {
                if let exportURL {
                    ShareLink("Share export file", item: exportURL)
                }
                Button("Export my data") { export() }
                Button("Restore from file") { showRestorePicker = true }
                    .disabled(!storeEmpty)
                if auth.isSignedIn, backup.isConfigured {
                    Button(downloading ? "Downloading backup…" : "Restore from backup") { downloadBackup() }
                        .disabled(!storeEmpty || downloading)
                        .accessibilityIdentifier("restoreFromBackupButton")
                }
            }
            Section("About") {
                NavigationLink("Privacy") { PrivacyView() }
                    .accessibilityIdentifier("privacyLink")
                LabeledContent("App", value: appVersion)
                LabeledContent("Core", value: CoreBridge.version())
            }
            // In every build: the repair path during the TestFlight gate
            // (glance pass §8).
            Section {
                Button("Check diary now") { Task { await diaryCheck.check(store: store) } }
                    .disabled(diaryCheck.state == .checking)
                    .accessibilityIdentifier("checkDiaryButton")
                Text(checkStatusText)
                    .font(.footnote)
                    .foregroundStyle(checkStatusColor)
                    .accessibilityIdentifier("diaryCheckStatus")
                if !diaryCheck.reportFiles.isEmpty {
                    ShareLink("Share mismatch reports", items: diaryCheck.reportFiles)
                        .accessibilityIdentifier("shareReportsButton")
                }
                Button("Rebuild projections") { confirmRebuild = true }
                    .accessibilityIdentifier("rebuildButton")
            } header: {
                Text("Data")
            } footer: {
                Text("Compares your diary with the screens. Rebuild repairs the screens from the diary; the diary is not changed.")
            }
                    }
            // Athletic Blue: rows on the theme's card surface.
            .listRowBackground(Theme.card)
        }
        .confirmationDialog("Rebuild projections", isPresented: $confirmRebuild, titleVisibility: .visible) {
            Button("Rebuild") {
                do {
                    try store.rebuild()
                    message = "Projections rebuilt."
                    Task { await diaryCheck.check(store: store) }
                } catch { message = error.localizedDescription }
            }
        } message: {
            Text(rebuildMessage)
        }
        .scrollContentBackground(.hidden)
        .contentMargins(.bottom, barInset, for: .scrollContent)
        .background(Theme.screenBackground)
        .navigationTitle("More")
        .fullScreenCover(isPresented: $showSignIn) {
            SignInScreen(variant: SignInGate().initialVariant) {
                SignInGate().recordSignedIn()
                showSignIn = false
            }
            .overlay(alignment: .topTrailing) {
                Button { showSignIn = false } label: {
                    Image(systemName: "xmark.circle.fill").font(.title).foregroundStyle(.white.opacity(0.7))
                }
                .padding()
                .accessibilityLabel("Close")
            }
        }
        .task(id: store.revision) {
            storeEmpty = (try? store.isEmpty()) ?? false
            hasUnknown = (try? store.hasUnknownEvents()) ?? false
        }
        .fileImporter(isPresented: $showRestorePicker, allowedContentTypes: [.json]) { result in
            pick(result)
        }
        .alert("Restore diary", isPresented: Binding(get: { pendingRestore != nil }, set: { if !$0 { pendingRestore = nil } })) {
            TextField("Type RESTORE", text: $confirmText)
            Button("Restore", role: .destructive) { restore() }
            Button("Cancel", role: .cancel) { pendingRestore = nil }
        } message: {
            Text("\(pendingRestore?.events.count ?? 0) entries will be restored. Type RESTORE to confirm.")
        }
    }

    private func export() {
        do {
            let file = try DiaryFile(records: try store.allEvents(), appVersion: appVersion, coreVersion: CoreBridge.version())
            let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
            let url = FileManager.default.temporaryDirectory.appending(path: "workout-diary-\(stamp).json")
            try file.encoded().write(to: url, options: .atomic)
            exportURL = url
            message = "Export ready: \(file.events.count) entries."
        } catch {
            message = "Export failed: \(error.localizedDescription)"
        }
    }

    private func pick(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            let file = try DiaryFile.decode(try Data(contentsOf: url))
            try file.validate()
            confirmText = ""
            pendingRestore = file
        } catch {
            message = "Restore failed: \(error.localizedDescription)"
        }
    }

    /// Restore from backup (M6.5): download and check every page, then the
    /// same RESTORE confirmation and restore as Restore from file.
    private func downloadBackup() {
        downloading = true
        Task {
            defer { downloading = false }
            do {
                let file = try await backup.downloadForRestore(appVersion: appVersion)
                confirmText = ""
                pendingRestore = file
            } catch {
                message = "Restore failed: \(error.localizedDescription)"
            }
        }
    }

    private func restore() {
        guard let file = pendingRestore else { return }
        pendingRestore = nil
        guard confirmText == "RESTORE" else {
            message = "Not restored: the confirmation text didn't match."
            return
        }
        do {
            try store.restore(from: file)
            message = "Restored \(file.events.count) entries."
        } catch {
            message = "Restore failed: \(error.localizedDescription)"
        }
    }
}
