//
//  WorkoutAppApp.swift
//  WorkoutApp
//
//  Created by Jesse Ngolab on 11/18/26.
//

import SwiftData
import SwiftUI

@main
struct WorkoutAppApp: App {
    private let container: ModelContainer
    @State private var store: EventStore
    @State private var importer = ImportCoordinator()
    @State private var diaryCheck = DiaryCheckStatus()
    @State private var auth = AuthState()
    @State private var backup = BackupController()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        Theme.applySegmentedControlAppearance()
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-reset-store") {
            StoreFactory.deleteStore()
            // Also clear unfinished imports, so tests start clean.
            try? FileManager.default.removeItem(at: ImportDraftStore.standard.directory)
            try? FileManager.default.removeItem(at: ImportInbox.standard.directory)
            ProgramDraft.clear()
            // And the saved settings (plates, picks, "Back up this iPhone"), so one
            // test's choices don't change the next one. Launch arguments such as
            // `-weightUnit` sit in the argument domain and still apply.
            if let id = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: id) }
            // UI tests skip the sign-in screen with `-skip-sign-in` on every
            // launch. Nothing is saved here: a saved "continued offline" flag
            // would hide the screen from later Xcode runs on this simulator.
        }
        do {
            container = try StoreFactory.makeContainer(inMemory: args.contains("-in-memory-store"))
        } catch {
            // Without a store nothing can be logged safely; stop loudly.
            fatalError("Could not open the diary store: \(error)")
        }
        _store = State(initialValue: EventStore(context: container.mainContext))
    }

    var body: some Scene {
        WindowGroup {
            // Epic 1b: the launch sign-in screen (JBN's mockup, 2026-11-24).
            LaunchGate(gate: SignInGate(isSignedIn: auth.isSignedIn)) {
                RootView()
                    .environment(store)
                    .environment(importer)
                    .environment(diaryCheck)
            }
            .environment(auth)
            .environment(backup)
            // The sign-in screen restores a backup into the store (AccountSwitch).
            .environment(store)
            .task {
                if Self.runsDiaryCheckAtLaunch { await diaryCheck.check(store: store) }
            }
            // Backup (Epic 1b M6.4): on launch, on sign-in or sign-out, when
            // the app becomes active, and a few seconds after the diary changes.
            .task(id: auth.isSignedIn) { backup.update(store: store, signedIn: auth.isSignedIn) }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    Task { await backup.syncNow() }
                    // Links and text shared from Safari (import phase 6).
                    Task { await importer.importShared() }
                }
            }
            .onChange(of: store.revision) { backup.diaryChanged() }
        }
        .modelContainer(container)
    }

    /// The automatic launch check (E2) is off in XCTest runs; a test that
    /// verifies the launch wiring passes `-enable-diary-check`.
    private static var runsDiaryCheckAtLaunch: Bool {
        let info = ProcessInfo.processInfo
        if info.arguments.contains("-enable-diary-check") { return true }
        return info.environment["XCTestConfigurationFilePath"] == nil && !info.arguments.contains("-reset-store")
    }
}
