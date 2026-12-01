import Foundation
import Testing
@testable import WorkoutApp

/// Epic 1b M6.4: backup runs only when signed in and turned on by the user
/// (JBN-decision, 2026-11-29: no test data in the backup).
@MainActor
struct BackupControllerTests {
    private func defaults() -> UserDefaults {
        let name = "backup-controller-\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return d
    }

    @Test func backupIsOffByDefault() throws {
        let backup = BackupController(defaults: defaults())
        #expect(!backup.isEnabledByUser)
        backup.update(store: try makeStore(), signedIn: true)
        #expect(backup.status == .off, "signed in is not enough: the user turns it on")
    }

    @Test func turningItOnNeedsSignIn() throws {
        let backup = BackupController(defaults: defaults())
        backup.setEnabled(true, store: try makeStore(), signedIn: false)
        #expect(backup.isEnabledByUser)
        #expect(backup.status == .off)
    }

    @Test func turningItOffStops() throws {
        let store = try makeStore()
        let backup = BackupController(defaults: defaults())
        backup.setEnabled(true, store: store, signedIn: true)
        backup.setEnabled(false, store: store, signedIn: true)
        #expect(backup.status == .off)
    }

    @Test func theEndpointIsTheDeployedFunctionURL() throws {
        let config = try #require(BackupConfig.current)
        #expect(config.region == "us-east-2")
        #expect(config.endpoint.host()?.hasSuffix(".lambda-url.us-east-2.on.aws") == true)
    }
}
