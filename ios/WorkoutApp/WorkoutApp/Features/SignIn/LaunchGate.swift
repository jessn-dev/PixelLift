import SwiftUI

/// Shows the sign-in screen at launch when `SignInGate` says so, otherwise
/// the app. Logging never waits on it: the diary opens the moment the user
/// continues.
///
/// **Placeholder:** backup sign-in (Apple token to the Cognito user pool, then
/// identity-pool credentials) lands after the M6.1 spike and the first deploy
/// of the pools. Until then a successful Apple sign-in says so and opens the
/// app offline.
struct LaunchGate<Content: View>: View {
    private let gate: SignInGate
    @State private var showsSignIn: Bool
    @State private var notice: String?
    private let content: () -> Content

    init(gate: SignInGate = SignInGate(), @ViewBuilder content: @escaping () -> Content) {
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
                case .apple:
                    // No backup endpoint yet (BackupConfig.current is nil).
                    notice = "Signed in with Apple. Backup isn't switched on in this beta yet, so PixelLift keeps everything on this iPhone for now."
                }
            }
            .alert("Backup is coming", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) {
                Button("OK") {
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
