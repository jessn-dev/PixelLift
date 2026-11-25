import AuthenticationServices
import os
import SwiftUI

/// What the sign-in screen asks the app to do.
enum SignInOutcome: Equatable {
    /// Apple returned a credential: hand it to the backup sign-in.
    case apple(identityToken: Data, user: String)
    case continueOffline
}

/// The launch sign-in screen from the author's mockup (2026-11-24): the
/// PixelLift wordmark, the bench art, then "Welcome back" + Sign in, or
/// "Log your first set" + Sign up, with a link to switch. "Continue offline"
/// shows during the beta only (`BetaFlags.showsContinueOffline`).
///
/// Apple creates the account on first use, so both buttons run the same
/// request; the variant only sets the words.
struct SignInView: View {
    @State var variant: SignInVariant
    var showsContinueOffline = BetaFlags.showsContinueOffline
    let onOutcome: (SignInOutcome) -> Void
    @State private var errorMessage: String?

    var body: some View {
        ZStack {
            Self.background.ignoresSafeArea()
            GeometryReader { proxy in
            ScrollView {
                VStack(spacing: 0) {
                    PixelWordmark(height: 84)
                        .padding(.top, 24)
                        .padding(.horizontal, 48)
                    Image("SignInHero")
                        .resizable()
                        .interpolation(.none)
                        .scaledToFit()
                        .frame(maxWidth: 360)
                        .padding(.horizontal, 24)
                        .padding(.top, 4)
                        .accessibilityHidden(true)
                    Spacer(minLength: 12).frame(maxHeight: 48)
                    Text(title)
                        .font(.largeTitle.weight(.bold))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                        .padding(.top, 20)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("signInTitle")
                    SignInWithAppleButton(variant == .welcomeBack ? .signIn : .signUp) { request in
                        request.requestedScopes = [] // the backup needs no name or email
                    } onCompletion: { result in
                        handle(result)
                    }
                    .signInWithAppleButtonStyle(.black)
                    .frame(height: 56)
                    .frame(maxWidth: 380)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Color.white.opacity(0.08)))
                    .padding(.horizontal, 32)
                    .padding(.top, 28)
                    .accessibilityIdentifier("signInWithApple")
                    switchLink
                        .padding(.top, 18)
                    if let errorMessage {
                        Text(errorMessage)
                            .font(.footnote)
                            .foregroundStyle(Theme.orange)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 32)
                            .padding(.top, 12)
                    }
                    Spacer(minLength: 0)
                    if showsContinueOffline {
                        Button("Continue offline") { onOutcome(.continueOffline) }
                            .font(.body)
                            .foregroundStyle(.white.opacity(0.9))
                            .padding(.vertical, 12)
                            .padding(.top, 28)
                            .accessibilityIdentifier("continueOffline")
                    }
                }
                .frame(maxWidth: .infinity, minHeight: proxy.size.height)
                .padding(.bottom, 24)
            }
            .scrollBounceBehavior(.basedOnSize)
            }
        }
        .preferredColorScheme(.dark)
    }

    private var title: String { variant == .welcomeBack ? "Welcome back" : "Log your first set" }

    private var switchLink: some View {
        HStack(spacing: 4) {
            Text(variant == .welcomeBack ? "New here?" : "Already have an account?")
                .foregroundStyle(.white.opacity(0.85))
            Button(variant == .welcomeBack ? "Sign up" : "Log in") {
                errorMessage = nil
                withAnimation(.easeOut(duration: 0.2)) { variant = variant.toggled }
            }
            .foregroundStyle(PixelWordmark.blue)
            .fontWeight(.semibold)
            .accessibilityIdentifier("signInSwitch")
        }
        .font(.callout)
    }

    private func handle(_ result: Result<ASAuthorization, any Error>) {
        switch result {
        case .success(let auth):
            guard let credential = auth.credential as? ASAuthorizationAppleIDCredential,
                  let token = credential.identityToken else {
                errorMessage = "Apple didn't return a sign-in token. Please try again."
                return
            }
            errorMessage = nil
            onOutcome(.apple(identityToken: token, user: credential.user))
        case .failure(let error):
            if (error as? ASAuthorizationError)?.code == .canceled { return }
            errorMessage = "Sign in with Apple didn't finish. Please try again."
            Log.backup.error("apple sign-in failed: \((error as NSError).code)")
        }
    }

    /// Deep navy, lighter at the top, as in the mockup.
    static let background = LinearGradient(
        colors: [Color(red: 0.05, green: 0.09, blue: 0.20), Color(red: 0.02, green: 0.04, blue: 0.10)],
        startPoint: .top, endPoint: .bottom)
}

#Preview("Welcome back") {
    SignInView(variant: .welcomeBack) { _ in }
}

#Preview("Log your first set") {
    SignInView(variant: .newUser) { _ in }
}
