import Foundation

/// The app's one Cognito session (Keychain-backed). Used by the launch
/// sign-in screen now, and by backup once it is switched on.
nonisolated enum AppAuth {
    static let session = CognitoSession(
        client: CognitoAuthClient(config: .family, transport: URLSessionTransport()),
        store: KeychainTokenStore())

    /// Read synchronously at launch, before the session actor is asked.
    static var hasStoredSession: Bool { KeychainTokenStore().load() != nil }
}
