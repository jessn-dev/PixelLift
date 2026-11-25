import SwiftUI

/// Shows the sign-in screen at launch when `SignInGate` says so, otherwise
/// the app. Logging never waits on it: the diary opens the moment the user
/// continues.
///
/// Sign in with Apple goes to the family user pool (`AppAuth.session`): the
/// native sheet's token signs the user up the first time and signs them in
/// through the pool's Apple triggers. Backup itself stays off until the
/// backup Lambda is switched to Cognito identity (`BackupConfig.current`).
struct LaunchGate<Content: View>: View {
    private let gate: SignInGate
    @State private var showsSignIn: Bool
    @State private var notice: String?
    @State private var signingIn = false
    private let content: () -> Content

    init(gate: SignInGate = SignInGate(isSignedIn: AppAuth.hasStoredSession),
         @ViewBuilder content: @escaping () -> Content) {
        self.gate = gate
        _showsSignIn = State(initialValue: gate.showsAtLaunch)
        self.content = content
    }

    var body: some View {
        if showsSignIn {
            SignInView(variant: gate.initialVariant) { outcome in
                switch outcome {
                case .continueOffline:
                    gate.recordContinuedOffline()
                    showsSignIn = false
                case .apple(let token, let user, let email, let rawNonce):
                    guard !signingIn, let tokenString = String(data: token, encoding: .utf8) else { return }
                    signingIn = true
                    Task {
                        do {
                            try await AppAuth.session.signInWithApple(appleToken: tokenString, appleUser: user,
                                                                      email: email, rawNonce: rawNonce)
                            gate.recordSignedIn()
                            showsSignIn = false
                        } catch {
                            notice = "Sign in didn't finish: \(error.localizedDescription) You can keep logging offline and try again from Settings."
                        }
                        signingIn = false
                    }
                }
            }
            .overlay {
                if signingIn { ProgressView().controlSize(.large).tint(.white) }
            }
            .alert("Sign in with Apple", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) {
                Button("Try again", role: .cancel) {}
                Button("Continue offline") {
                    gate.recordContinuedOffline()
                    showsSignIn = false
                }
            } message: {
                Text(notice ?? "")
            }
            .transition(.opacity)
        } else {
            content()
        }
    }
}
