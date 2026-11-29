import Foundation
import Testing
@testable import WorkoutApp

struct SignInGateTests {
    /// One fixed suite per test (named after it), cleared first, so runs
    /// don't leave a new preferences file behind each time.
    private func defaults(_ test: String = #function) -> UserDefaults {
        let name = "sign-in-gate-tests-" + test.filter(\.isLetter)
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
        #expect(!SignInGate(defaults: defaults(), arguments: ["-skip-sign-in"], environment: app).showsAtLaunch)
        #expect(SignInGate(defaults: defaults(), arguments: ["-show-sign-in"], environment: xctest).showsAtLaunch)
    }

    @Test func skippingForTestsSavesNothing() {
        let d = defaults()
        _ = SignInGate(defaults: d, arguments: ["-skip-sign-in"], environment: app).showsAtLaunch
        #expect(SignInGate(defaults: d, arguments: [], environment: app).showsAtLaunch,
                "a later normal launch still shows the screen")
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

struct SignInNonceTests {
    @Test func noncesAreRandomAndHashedAsHex() {
        let a = SignInView.makeNonce(), b = SignInView.makeNonce()
        #expect(a != b)
        #expect(a.count == 43, "32 bytes in base64url, no padding")
        #expect(!a.contains("+") && !a.contains("/") && !a.contains("="))
        // SHA-256("abc"), the FIPS 180-2 test vector.
        #expect(SignInView.sha256("abc") == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    }
}
