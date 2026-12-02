import Foundation

/// Which sign-in screen to show (JBN's mockup, 2026-11-24).
nonisolated enum SignInVariant: Equatable, Sendable {
    /// "Welcome back" + "Sign in with Apple": this phone has signed in before.
    case welcomeBack
    /// "Log your first set" + "Sign up with Apple": no sign-in on this phone yet.
    case newUser

    var toggled: SignInVariant { self == .welcomeBack ? .newUser : .welcomeBack }
}

/// Beta switches (JBN-decision, 2026-11-24).
nonisolated enum BetaFlags {
    /// "Continue offline" is on the sign-in screen, and it stays there at public
    /// launch (JBN-decision 2026-12-01): App Store rule 5.1.1(v) forbids
    /// requiring an account for features that don't need one, and logging doesn't.
    static let showsContinueOffline = true
}

/// Decides whether the launch sign-in screen shows, and which variant. Pure
/// apart from `UserDefaults`, so it is unit-tested.
nonisolated struct SignInGate {
    static let continuedOfflineKey = "signIn.continuedOffline"
    static let hasSignedInKey = "signIn.hasSignedInOnThisPhone"

    let defaults: UserDefaults
    /// A live backup session exists (the Cognito credentials provider says so).
    /// Always false until the provider lands after the M6.1 spike.
    let isSignedIn: Bool
    /// The backup state file's bound identity: set once this phone backed up.
    let boundIdentity: String?
    let arguments: [String]
    let environment: [String: String]

    init(defaults: UserDefaults = .standard, isSignedIn: Bool = false, boundIdentity: String? = nil,
         arguments: [String] = ProcessInfo.processInfo.arguments,
         environment: [String: String] = ProcessInfo.processInfo.environment) {
        self.defaults = defaults
        self.isSignedIn = isSignedIn
        self.boundIdentity = boundIdentity
        self.arguments = arguments
        self.environment = environment
    }

    /// Off in unit-test runs, with `-reset-store`, and with `-skip-sign-in`
    /// (which UI tests pass on every launch, relaunches included), so existing
    /// tests still open on Home. A test of the screen itself passes
    /// `-show-sign-in`. Nothing here is saved, so test runs never hide the
    /// screen from a later Xcode run on the same simulator.
    var isEnabled: Bool {
        if arguments.contains("-show-sign-in") { return true }
        return environment["XCTestConfigurationFilePath"] == nil
            && !arguments.contains("-reset-store")
            && !arguments.contains("-skip-sign-in")
    }

    /// This phone has had an account before: signed out since, or the session
    /// expired. (UserDefaults: a reinstall forgets it, and the screen shows
    /// "Log your first set" with its "Log in" link.)
    var hasSignedInBefore: Bool { boundIdentity != nil || defaults.bool(forKey: Self.hasSignedInKey) }

    /// Show at launch unless signed in now or the user chose to continue offline.
    var showsAtLaunch: Bool {
        isEnabled && !isSignedIn && !defaults.bool(forKey: Self.continuedOfflineKey)
    }

    var initialVariant: SignInVariant { hasSignedInBefore ? .welcomeBack : .newUser }

    func recordContinuedOffline() { defaults.set(true, forKey: Self.continuedOfflineKey) }
    func recordSignedIn() { defaults.set(true, forKey: Self.hasSignedInKey) }
}
