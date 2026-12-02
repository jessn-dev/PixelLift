import AuthenticationServices
import CryptoKit
import os
import SwiftUI

/// What the sign-in screen asks the app to do.
enum SignInOutcome: Equatable {
    /// Apple returned a credential: hand it to the backup sign-in.
    /// `rawNonce` is the value whose SHA-256 went into the request; the
    /// Cognito verify trigger checks the token's `nonce` against it.
    /// `email` and `name` come only the first time this Apple ID signs in to
    /// PixelLift (Apple sends them once): the email is the real address or a
    /// Hide My Email relay.
    case apple(identityToken: Data, user: String, email: String?, name: String?, rawNonce: String)
    case continueOffline
}

/// The launch sign-in screen from JBN's mockup (2026-11-24): the
/// PixelLift wordmark, the bench art, then "Welcome back" + Sign in, or
/// "Log your first set" + Sign up, with a link to switch. "Continue offline"
/// shows during the beta only (`BetaFlags.showsContinueOffline`).
///
/// Apple creates the account on first use, so both buttons run the same
/// request; the variant only sets the words. Sign-up asks for the Apple email
/// (JBN-decision, 2026-11-24) and name (JBN-decision, 2026-12-01: shown in
/// Profile); sign-in is the native Face ID sheet.
struct SignInView: View {
    @State var variant: SignInVariant
    var showsContinueOffline = BetaFlags.showsContinueOffline
    let onOutcome: (SignInOutcome) -> Void
    @State private var errorMessage: String?
    @State private var rawNonce = ""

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
                        .foregroundStyle(Theme.textPrimary)
                        .multilineTextAlignment(.center)
                        .padding(.top, 20)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("signInTitle")
                    SignInWithAppleButton(variant == .welcomeBack ? .signIn : .signUp) { request in
                        request.requestedScopes = [.fullName, .email]
                        rawNonce = Self.makeNonce()
                        request.nonce = Self.sha256(rawNonce)
                    } onCompletion: { result in
                        handle(result)
                    }
                    .signInWithAppleButtonStyle(.black)
                    .frame(height: 56)
                    .frame(maxWidth: 380)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(Theme.raised))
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
            onOutcome(.apple(identityToken: token, user: credential.user, email: credential.email,
                             name: Self.displayName(credential.fullName), rawNonce: rawNonce))
        case .failure(let error):
            if (error as? ASAuthorizationError)?.code == .canceled { return }
            errorMessage = "Sign in with Apple didn't finish. Please try again."
            Log.backup.error("apple sign-in failed: \((error as NSError).code)")
        }
    }

    /// "Jesse Ngolab" from Apple's name parts, or nil when Apple sent none.
    nonisolated static func displayName(_ parts: PersonNameComponents?) -> String? {
        guard let parts else { return nil }
        let name = PersonNameComponentsFormatter().string(from: parts).trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? nil : name
    }

    /// 32 random bytes, base64url, for the Sign in with Apple nonce.
    nonisolated static func makeNonce() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    nonisolated static func sha256(_ s: String) -> String {
        SHA256.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// Deep navy, lighter at the top, as in the mockup.
    static let background = LinearGradient(
        colors: [Palette.darkCyan.color, Palette.deepBlue.color],
        startPoint: .top, endPoint: .bottom)
}

#Preview("Welcome back") {
    SignInView(variant: .welcomeBack) { _ in }
}

#Preview("Log your first set") {
    SignInView(variant: .newUser) { _ in }
}
