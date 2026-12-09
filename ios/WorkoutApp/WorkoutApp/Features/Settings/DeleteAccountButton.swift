import AuthenticationServices
import SwiftUI

/// Settings › Account › Delete account (Guideline 5.1.1(v), 2026-12-02).
/// Confirms, asks Apple to confirm (which gives the code that revokes Sign in
/// with Apple), then deletes the backup and the sign-in. The workouts on
/// this iPhone stay.
struct DeleteAccountButton: View {
    @Environment(AuthState.self) private var auth
    @Environment(BackupController.self) private var backup
    @Environment(EventStore.self) private var store
    @State private var confirm = false
    @State private var askApple = false
    @State private var working = false
    @State private var outcome: AccountDeletion.Outcome?

    var body: some View {
        Button(role: .destructive) { confirm = true } label: {
            if working {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Deleting account…")
                }
            } else {
                Text("Delete account")
            }
        }
        .disabled(working)
        .accessibilityIdentifier("deleteAccount")
        // A new button (back on More after switching tabs mid-deletion) has no
        // alert to wait for.
        .onAppear { if auth.signOutAfterDeletion { Task { await auth.signOut() } } }
        // Back on More before the deletion ended: the deletion finished in the
        // old button, so this one has no outcome and no alert to wait for.
        .onChange(of: auth.signOutAfterDeletion) { _, pending in
            if pending, outcome == nil { Task { await auth.signOut() } }
        }
        .confirmationDialog("Delete your PixelLift account?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Delete account", role: .destructive) { askApple = true }
        } message: {
            Text("Your backup and your sign-in are deleted, and PixelLift is removed from Sign in with Apple. "
                 + "This can't be undone. Your workouts stay on this iPhone; export them first if you want a copy.")
        }
        .sheet(isPresented: $askApple) {
            AppleConfirmSheet { code in
                askApple = false
                run(code: code)
            } onCancel: {
                askApple = false
            }
            .presentationDetents([.medium])
        }
        .alert(title, isPresented: Binding(get: { outcome != nil }, set: { if !$0 { closeOutcome() } })) {
            switch outcome {
            case .backupFailed, .signInFailed:
                Button("Try again") { askApple = true }
                Button("Cancel", role: .cancel) {}
            default:
                Button("OK", role: .cancel) {}
            }
        } message: {
            Text(message)
        }
    }

    private var title: String {
        switch outcome {
        case .deleted: "Account deleted"
        case .backupFailed, .signInFailed: "Couldn't delete your account"
        case nil: ""
        }
    }

    private var message: String {
        switch outcome {
        case .deleted(let revoked):
            revoked
                ? "Your backup and sign-in are gone. Your workouts are still on this iPhone."
                : "Your backup and sign-in are gone. Your workouts are still on this iPhone. "
                    + "To finish, remove PixelLift in Settings › your name › Sign in with Apple."
        case .backupFailed(let why): "Nothing was deleted. \(why)"
        case .signInFailed(let why): "Your backup was deleted, but your sign-in wasn't. \(why)"
        case nil: ""
        }
    }

    private func run(code: String?) {
        working = true
        Task {
            let result = await AccountDeletion.deleteAccount(appleCode: code, backup: backup)
            switch result {
            case .deleted: auth.accountDeleted()
            // Nothing was deleted: back up again as before (it was stopped for
            // the deletion).
            case .backupFailed: backup.update(store: store, signedIn: auth.isSignedIn)
            case .signInFailed: break
            }
            outcome = result
            working = false
        }
    }

    /// The alert closed. After a deletion the screens show signed out only
    /// now, so the "Account deleted" alert (with the Apple step) stays up
    /// until it is read.
    private func closeOutcome() {
        let deleted = if case .deleted = outcome { true } else { false }
        outcome = nil
        if deleted { Task { await auth.signOut() } }
    }
}

/// "Confirm with Apple": one more Sign in with Apple, for the authorization
/// code that lets the server revoke PixelLift's grant.
private struct AppleConfirmSheet: View {
    let onCode: (String?) -> Void
    let onCancel: () -> Void
    @State private var failed = false

    var body: some View {
        VStack(spacing: 18) {
            Text("Confirm with Apple").font(.title2.bold())
            Text("Apple confirms it's you, then your account is deleted.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            SignInWithAppleButton(.continue) { request in
                request.requestedScopes = []
            } onCompletion: { result in
                switch result {
                case .success(let auth):
                    let code = (auth.credential as? ASAuthorizationAppleIDCredential)?
                        .authorizationCode.flatMap { String(data: $0, encoding: .utf8) }
                    onCode(code)
                case .failure(let error):
                    if (error as? ASAuthorizationError)?.code == .canceled { return }
                    failed = true
                }
            }
            .signInWithAppleButtonStyle(.white)
            .frame(height: 50)
            .accessibilityIdentifier("confirmWithApple")
            if failed {
                Text("Apple didn't confirm. Try again.").foregroundStyle(Theme.red).font(.footnote)
            }
            Button("Cancel", role: .cancel) { onCancel() }
        }
        .padding(24)
    }
}
