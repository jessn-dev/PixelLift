import SwiftUI

/// Shows the sign-in screen at launch when `SignInGate` says so, otherwise
/// the app. Logging never waits on it: the diary opens the moment the user
/// continues.
struct LaunchGate<Content: View>: View {
    @Environment(AuthState.self) private var auth
    private let gate: SignInGate
    @State private var showsSignIn: Bool
    /// Set by Log out: the sign-in screen then says "Welcome back".
    @State private var loggedOut = false
    private let content: () -> Content

    init(gate: SignInGate, @ViewBuilder content: @escaping () -> Content) {
        self.gate = gate
        _showsSignIn = State(initialValue: gate.showsAtLaunch)
        self.content = content
    }

    var body: some View {
        Group {
            if showsSignIn {
                // After Log out the variant is "Welcome back" (this iPhone has signed in).
                SignInScreen(variant: loggedOut ? .welcomeBack : gate.initialVariant,
                             showsContinueOffline: BetaFlags.showsContinueOffline) {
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
        // Log out ends on the sign-in screen (JBN-decision, 2026-12-01).
        .onChange(of: auth.isSignedIn) { _, signedIn in
            if !signedIn {
                loggedOut = true
                showsSignIn = true
            }
        }
    }
}

/// The sign-in screen plus the work behind it: Sign in with Apple goes to the
/// family user pool (`AppAuth.session`). The native sheet's token creates the
/// user the first time and signs them in through the pool's Apple triggers.
/// Used at launch and from Settings. On an iPhone with no entries, signing in
/// restores the account's backup (`AccountSwitch`, JBN-decision 2026-12-01).
struct SignInScreen: View {
    @Environment(AuthState.self) private var auth
    @Environment(EventStore.self) private var store
    @Environment(BackupController.self) private var backup
    let variant: SignInVariant
    var showsContinueOffline = false
    let onSignedIn: () -> Void
    var onContinueOffline: () -> Void = {}
    /// Shows a Close button (Settings › Sign in). Hidden while signing in and
    /// restoring: closing then left the sign-in running underneath and lost
    /// its alerts.
    var onClose: (() -> Void)?
    @State private var notice: String?
    @State private var signingIn = false
    @State private var restoring = false
    /// Shown when the backup couldn't be restored after signing in.
    @State private var restoreNotice: String?
    /// Entries restored after signing in; backup stays off until turned on.
    @State private var restoredEntries: Int?
    /// Another iPhone is this account's active device: "Take over?".
    @State private var otherPhone: ActiveElsewhere?

    var body: some View {
        SignInView(variant: variant, showsContinueOffline: showsContinueOffline) { outcome in
            switch outcome {
            case .continueOffline:
                onContinueOffline()
            case .apple(let token, let user, let email, let name, let rawNonce):
                guard !signingIn, let tokenString = String(data: token, encoding: .utf8) else { return }
                signingIn = true
                Task {
                    do {
                        try await AppAuth.session.signInWithApple(appleToken: tokenString, appleUser: user,
                                                                  email: email, name: name, rawNonce: rawNonce)
                        // An empty diary gets restored, and a restore leaves backup off.
                        // Switch it off before the screens show signed in, so automatic
                        // backup can't start while the restore writes the diary.
                        if (try? store.isEmpty()) == true {
                            backup.setEnabled(false, store: store, signedIn: false)
                        }
                        auth.didSignIn()
                        await restore(takeOver: false)
                    } catch {
                        notice = "Sign in didn't finish: \(error.localizedDescription)"
                    }
                    signingIn = false
                }
            }
        }
        // A full-screen cover while signing in and restoring: the bare spinner
        // and text used to sit on top of "Welcome back" and stayed over a
        // tappable Sign in button (TestFlight feedback, build 13, 2026-12-04).
        .overlay {
            if signingIn {
                ZStack {
                    Theme.background.opacity(0.94).ignoresSafeArea()
                    VStack(spacing: 16) {
                        ProgressView().controlSize(.large).tint(Theme.accent)
                        Text(restoring ? "Restoring your workouts…" : "Signing in…")
                            .font(.headline).foregroundStyle(Theme.textPrimary)
                        if restoring {
                            Text("Keep PixelLift open until this finishes.")
                                .font(.subheadline).foregroundStyle(Theme.textSecondary)
                                .multilineTextAlignment(.center)
                        }
                    }
                    .padding(28)
                    .frame(maxWidth: 320)
                    .background(Theme.card, in: RoundedRectangle(cornerRadius: Theme.corner))
                    .overlay(RoundedRectangle(cornerRadius: Theme.corner).stroke(Theme.cardStroke))
                    .padding(Theme.gutter)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("signInProgress")
                }
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: signingIn)
        .overlay(alignment: .topTrailing) {
            if let onClose, !signingIn {
                Button { onClose() } label: {
                    Image(systemName: "xmark.circle.fill").font(.title).foregroundStyle(.white.opacity(0.7))
                }
                .padding()
                .accessibilityLabel("Close")
            }
        }
        // One active phone per account (JBN-decisions 2026-12-04): Take over
        // restores here and stops the other iPhone; Cancel keeps the lifter
        // signed in with no restore and backup off.
        .alert("Signed in on another iPhone", isPresented: Binding(get: { otherPhone != nil },
                                                                 set: { if !$0 { otherPhone = nil } })) {
            Button("Take over") {
                otherPhone = nil
                signingIn = true
                Task {
                    await restore(takeOver: true)
                    signingIn = false
                }
            }
            Button("Cancel", role: .cancel) {
                backup.setEnabled(false, store: store, signedIn: true)
                onSignedIn()
            }
        } message: {
            Text(TakeOver.message(lastBackupAt: otherPhone?.lastBackupAt))
        }
        .alert("Couldn't restore your workouts", isPresented: Binding(get: { restoreNotice != nil },
                                                                     set: { if !$0 { restoreNotice = nil } })) {
            Button("OK") { onSignedIn() }
        } message: {
            Text("You're signed in, but your backup couldn't be restored: \(restoreNotice ?? ""). Nothing on this iPhone changed. Try again from More › My data › Restore from backup.")
        }
        .alert("Workouts restored", isPresented: Binding(get: { restoredEntries != nil },
                                                        set: { if !$0 { restoredEntries = nil } })) {
            Button("OK") { onSignedIn() }
        } message: {
            let n = restoredEntries ?? 0
            Text("\(n == 1 ? "1 entry" : "\(n) entries") restored from your backup. \"Back up this iPhone\" is off. If this is the iPhone you log on now, turn it on in More › Profile and backup. Log workouts on one device only.")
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

    /// Restores the account's backup after signing in and shows the outcome.
    private func restore(takeOver: Bool) async {
        restoring = true
        let result = await AccountSwitch.restoreAfterSignIn(store: store, backup: backup,
                                                            appVersion: AccountSwitch.appVersion,
                                                            takeOver: takeOver)
        restoring = false
        switch result {
        case .failed(let why): restoreNotice = why
        case .restored(let n): restoredEntries = n
        case .nothingToRestore: onSignedIn()
        case .activeElsewhere(let at): otherPhone = ActiveElsewhere(lastBackupAt: at)
        }
    }
}

/// "Log out" with a confirmation, used on Profile and in More (JBN-decision,
/// 2026-12-01): backs up every entry, erases this iPhone, then shows the
/// sign-in screen. If the backup can't confirm every entry, nothing is erased
/// and the lifter chooses: try again, log out keeping the workouts here, or
/// cancel.
struct LogOutButton: View {
    @Environment(AuthState.self) private var auth
    @Environment(EventStore.self) private var store
    @Environment(BackupController.self) private var backup
    @State private var confirm = false
    @State private var working = false
    @State private var failed: BackupStatus?

    var body: some View {
        Button(role: .destructive) { confirm = true } label: {
            if working {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Backing up…")
                }
            } else {
                Text("Log out")
            }
        }
        .disabled(working)
        .accessibilityIdentifier("logOut")
        .confirmationDialog("Log out of PixelLift?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Back up and log out", role: .destructive) { logOut() }
        } message: {
            Text("Your workouts are backed up to your account, then erased from this iPhone. Sign in again to get them back.")
        }
        .alert("Couldn't back up", isPresented: Binding(get: { failed != nil }, set: { if !$0 { failed = nil } })) {
            Button("Try again") { logOut() }
            Button("Log out, keep workouts on this iPhone", role: .destructive) {
                Task { await AccountSwitch.logOutKeeping(backup: backup, auth: auth) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Nothing was erased. Backup said: \(failed?.title ?? "")")
        }
    }

    private func logOut() {
        working = true
        Task {
            let result = await AccountSwitch.logOutErasing(store: store, backup: backup, auth: auth)
            working = false
            if case .notBackedUp(let status) = result { failed = status }
        }
    }
}
