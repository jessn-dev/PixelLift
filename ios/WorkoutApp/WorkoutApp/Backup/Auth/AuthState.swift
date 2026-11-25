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

    init(store: any TokenStore = KeychainTokenStore()) {
        let tokens = store.load()
        isSignedIn = tokens != nil
        email = tokens.flatMap { Self.email(fromIdToken: $0.idToken) }
    }

    func didSignIn(store: any TokenStore = KeychainTokenStore()) {
        let tokens = store.load()
        isSignedIn = tokens != nil
        email = tokens.flatMap { Self.email(fromIdToken: $0.idToken) }
    }

    func signOut() async {
        await AppAuth.session.signOut()
        isSignedIn = false
        email = nil
    }

    /// Reads the `email` claim without verifying: display only. The server
    /// verifies the token on every backup call.
    nonisolated static func email(fromIdToken token: String) -> String? {
        let parts = token.split(separator: ".")
        guard parts.count == 3 else { return nil }
        var b64 = String(parts[1]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while b64.count % 4 != 0 { b64 += "=" }
        guard let data = Data(base64Encoded: b64),
              let claims = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return nil }
        return claims["email"] as? String
    }
}
