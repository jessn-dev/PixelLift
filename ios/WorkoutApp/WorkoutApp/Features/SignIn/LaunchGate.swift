import SwiftUI

/// Shows the sign-in screen at launch when `SignInGate` says so, otherwise
/// the app. Logging never waits on it: the diary opens the moment the user
/// continues.
struct LaunchGate<Content: View>: View {
    private let gate: SignInGate
    @State private var showsSignIn: Bool
    private let content: () -> Content

    init(gate: SignInGate, @ViewBuilder content: @escaping () -> Content) {
        self.gate = gate
        _showsSignIn = State(initialValue: gate.showsAtLaunch)
        self.content = content
    }

    var body: some View {
        if showsSignIn {
            SignInScreen(variant: gate.initialVariant, showsContinueOffline: BetaFlags.showsContinueOffline) {
                gate.recordSignedIn()
                showsSignIn = false
            } onContinueOffline: {
                gate.recordContinuedOffline()
                showsSignIn = false
            }
            .transition(.opacity)
        } else {
            content()
        }
    }
}

/// The sign-in screen plus the work behind it: Sign in with Apple goes to the
/// family user pool (`AppAuth.session`). The native sheet's token creates the
/// user the first time and signs them in through the pool's Apple triggers.
/// Used at launch and from Settings. Backup itself stays off until the backup
/// Lambda is switched to Cognito identity (`BackupConfig.current`).
struct SignInScreen: View {
    @Environment(AuthState.self) private var auth
    let variant: SignInVariant
    var showsContinueOffline = false
    let onSignedIn: () -> Void
    var onContinueOffline: () -> Void = {}
    @State private var notice: String?
    @State private var signingIn = false

    var body: some View {
        SignInView(variant: variant, showsContinueOffline: showsContinueOffline) { outcome in
            switch outcome {
            case .continueOffline:
                onContinueOffline()
            case .apple(let token, let user, let email, let rawNonce):
                guard !signingIn, let tokenString = String(data: token, encoding: .utf8) else { return }
                signingIn = true
                Task {
                    do {
                        try await AppAuth.session.signInWithApple(appleToken: tokenString, appleUser: user,
                                                                  email: email, rawNonce: rawNonce)
                        auth.didSignIn()
                        onSignedIn()
                    } catch {
                        notice = "Sign in didn't finish: \(error.localizedDescription)"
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
            if showsContinueOffline {
                Button("Continue offline") { onContinueOffline() }
            }
        } message: {
            Text((notice ?? "") + (showsContinueOffline ? " You can keep logging offline and sign in later from Settings." : ""))
        }
    }
}

/// "Log out" with a confirmation, used on Profile and in Settings. Logging out
/// keeps every entry on this iPhone.
struct LogOutButton: View {
    @Environment(AuthState.self) private var auth
    @State private var confirm = false

    var body: some View {
        Button("Log out", role: .destructive) { confirm = true }
            .accessibilityIdentifier("logOut")
            .confirmationDialog("Log out of PixelLift?", isPresented: $confirm, titleVisibility: .visible) {
                Button("Log out", role: .destructive) {
                    Task { await auth.signOut() }
                }
            } message: {
                Text("Your workouts stay on this iPhone.")
            }
    }
}
