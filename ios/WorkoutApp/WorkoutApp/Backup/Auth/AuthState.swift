import Foundation
import Observation

/// Whether a family member is signed in, for the screens: the Profile tab
/// shows only when signed in, and Settings offers "Sign in with Apple"
/// otherwise. Reads the Keychain once at launch; updated on sign-in and
/// sign-out.
@Observable
final class AuthState {
    private(set) var isSignedIn: Bool
    /// From the ID token: the Apple email or a Hide My Email relay.
    private(set) var email: String?
    /// From the ID token: the name Apple shared at sign-up, if any.
    private(set) var name: String?
    /// The account was deleted and the screens still show signed in: set
    /// when the deletion succeeds, cleared by `signOut()`. Kept here, not in
    /// the Delete account button, because switching tabs while it works
    /// destroys the button and its alert, and the sign-out never ran.
    private(set) var signOutAfterDeletion = false

    init(store: any TokenStore = KeychainTokenStore()) {
        (isSignedIn, email, name) = Self.read(store)
    }

    func didSignIn(store: any TokenStore = KeychainTokenStore()) {
        (isSignedIn, email, name) = Self.read(store)
    }

    /// Signed in, email and name from the stored tokens, for `init` and
    /// `didSignIn`.
    private static func read(_ store: any TokenStore) -> (Bool, String?, String?) {
        let tokens = store.load()
        return (tokens != nil,
                tokens.flatMap { email(fromIdToken: $0.idToken) },
                tokens.flatMap { claim("name", fromIdToken: $0.idToken) })
    }

    func signOut() async {
        await AppAuth.session.signOut()
        signOutAfterDeletion = false
        isSignedIn = false
        email = nil
        name = nil
    }

    /// After a successful account deletion: the screens sign out when the
    /// "Account deleted" alert closes, or at once if it can't show.
    func accountDeleted() { signOutAfterDeletion = true }

    /// Reads the `email` claim without verifying: display only. The server
    /// verifies the token on every backup call.
    nonisolated static func email(fromIdToken token: String) -> String? {
        claim("email", fromIdToken: token)
    }

    /// Reads one string claim without verifying: display only.
    nonisolated static func claim(_ key: String, fromIdToken token: String) -> String? {
        let parts = token.split(separator: ".")
        guard parts.count == 3 else { return nil }
        var b64 = String(parts[1]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while b64.count % 4 != 0 { b64 += "=" }
        guard let data = Data(base64Encoded: b64),
              let claims = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
        return (claims[key] as? String).flatMap { $0.isEmpty ? nil : $0 }
    }
}
