import Foundation
import Testing
@testable import WorkoutApp

struct SignInGateTests {
    private func defaults() -> UserDefaults {
        let name = "sign-in-gate-\(UUID().uuidString)"
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return d
    }

    private let app: [String: String] = [:] // not an XCTest run

    @Test func aNewPhoneShowsLogYourFirstSet() {
        let gate = SignInGate(defaults: defaults(), arguments: [], environment: app)
        #expect(gate.showsAtLaunch)
        #expect(gate.initialVariant == .newUser)
    }

    @Test func aPhoneThatSignedInBeforeShowsWelcomeBack() {
        let d = defaults()
        SignInGate(defaults: d, arguments: [], environment: app).recordSignedIn()
        let gate = SignInGate(defaults: d, arguments: [], environment: app)
        #expect(gate.showsAtLaunch, "signed out now, so the screen shows")
        #expect(gate.initialVariant == .welcomeBack)
        #expect(SignInGate(defaults: defaults(), boundIdentity: "id", arguments: [], environment: app).initialVariant == .welcomeBack)
    }

    @Test func signedInNowOrContinuedOfflineSkipsTheScreen() {
        #expect(!SignInGate(defaults: defaults(), isSignedIn: true, arguments: [], environment: app).showsAtLaunch)
        let d = defaults()
        SignInGate(defaults: d, arguments: [], environment: app).recordContinuedOffline()
        #expect(!SignInGate(defaults: d, arguments: [], environment: app).showsAtLaunch)
    }

    @Test func testsOpenOnHomeUnlessTheyAskForTheScreen() {
        let xctest = ["XCTestConfigurationFilePath": "/x"]
        #expect(!SignInGate(defaults: defaults(), arguments: [], environment: xctest).showsAtLaunch)
        #expect(!SignInGate(defaults: defaults(), arguments: ["-reset-store"], environment: app).showsAtLaunch)
        #expect(SignInGate(defaults: defaults(), arguments: ["-show-sign-in"], environment: xctest).showsAtLaunch)
    }

    @Test func theLinkSwitchesVariants() {
        #expect(SignInVariant.newUser.toggled == .welcomeBack)
        #expect(SignInVariant.welcomeBack.toggled == .newUser)
    }

    @MainActor @Test func theWordmarkSpellsBothWords() {
        let layout = PixelWordmark.layout
        #expect(!layout.cells.isEmpty)
        #expect(layout.width > layout.height, "two lines, wider than tall")
        for ch in "PIXELLIFT" { #expect(PixelWordmark.glyphs[ch]?.count == 7, "glyph \(ch)") }
    }
}
