import AuthenticationServices
import SwiftUI

/// Gates every other screen until there's an `AccountSession` — Sign in with Apple only, per #6,
/// with no email/OAuth/anonymous fallback. The raw nonce lives only as long as one request/response
/// round trip: minted in `onRequest`, hashed for Apple, then handed to `store.signIn` unhashed in
/// `onCompletion` so Supabase can verify it against the identity token's own nonce claim.
///
/// Straight after Account Deletion is asked for, it also says when the Account will be deleted, and
/// that signing in before then keeps it (#95).
struct SignInView: View {
    let store: AuthSessionStore

    @State private var currentNonce: String?
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(spacing: CuratrSpacing.section) {
            Spacer()
            VStack(spacing: CuratrSpacing.small) {
                Text("Curatr")
                    .curatrText(.screenTitle)
                Text("Sign in to start recording Entries.")
                    .curatrText(.secondary)
            }
            if let closesAt = store.scheduledAccountDeletion {
                VStack(spacing: CuratrSpacing.small) {
                    Text(AccountDeletion.scheduledMessage(closesAt: closesAt))
                        .curatrText(.control)
                    Text(AccountDeletion.subscriptionReminder)
                        .curatrText(.body)
                }
                .multilineTextAlignment(.center)
                .padding(.horizontal, CuratrSpacing.screenHorizontal)
            }
            SignInWithAppleButton(.signIn, onRequest: configure, onCompletion: handle)
                // Apple's own colours for each: black on light, white on dark. The button doesn't
                // pick up a new style in place, so a change of appearance makes a new one.
                .signInWithAppleButtonStyle(colorScheme == .dark ? .white : .black)
                .id(colorScheme)
                .frame(height: 50)
                .padding(.horizontal, CuratrSpacing.screenHorizontal)
            // Signing in is the age confirmation and the acceptance of the Terms — no extra tap, no
            // birth date (#184, CONTEXT.md Account).
            Text(Self.confirmationLine)
                .curatrText(.caption)
                .tint(CuratrColor.text)
                .multilineTextAlignment(.center)
                .padding(.horizontal, CuratrSpacing.screenHorizontal)
            if let message = store.signInFailure?.message {
                Text(message)
                    .curatrText(.secondary, color: CuratrColor.error)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, CuratrSpacing.screenHorizontal)
            }
            #if DEBUG
            // A personal (unpaid) Apple Developer team can't provision Sign in with Apple at
            // all, so the button above can never succeed there. A debug-only escape hatch — never
            // compiled into a Release build — landing on the Account that owns
            // `supabase/seed.sql`'s List, so a REAL_BACKEND save passes RLS — or on any other test
            // Account (`DebugTestAccount`). A real password grant, so it works against the deployed
            // project as well as the local stack (#75):
            Menu("Sign in as a test Account (DEBUG)") {
                ForEach(DebugTestAccount.all) { account in
                    Button {
                        Task { await store.signIn(email: account.email, password: DebugTestAccount.password) }
                    } label: {
                        Text(account.purpose)
                        Text(account.email)
                    }
                }
            }
            .curatrText(.caption)
            if let message = store.debugSignInFailureMessage {
                Text(message)
                    .curatrText(.caption, color: CuratrColor.error)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, CuratrSpacing.screenHorizontal)
            }
            #endif
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(CuratrColor.background)
    }

    /// Where the Terms of Use are published — beside the Privacy Policy the Terms themselves link to
    /// at `/privacy`.
    static let termsURL = URL(string: "https://getcuratr.app/terms")!

    /// "Terms" is the one tappable, underlined word.
    static var confirmationLine: AttributedString {
        var line = AttributedString("By continuing you confirm you're 16 or older and agree to the Terms.")
        if let range = line.range(of: "Terms") {
            line[range].link = termsURL
            line[range].underlineStyle = .single
        }
        return line
    }

    private func configure(_ request: ASAuthorizationAppleIDRequest) {
        let nonce = AppleSignInNonce.randomNonceString()
        currentNonce = nonce
        // Apple returns fullName/email only on this Account's very first authorization ever —
        // there's no way to ask again later. The name becomes the Account's display name and
        // Handle (#91); the email is never shown to anyone.
        request.requestedScopes = [.fullName, .email]
        request.nonce = AppleSignInNonce.sha256(nonce)
    }

    private func handle(_ result: Result<ASAuthorization, Error>) {
        switch result {
        case .success(let authorization):
            guard let nonce = currentNonce else {
                store.recordSignInFailure(SignInError.missingRequestNonce)
                return
            }
            guard
                let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                let idToken = credential.identityToken.flatMap({ String(data: $0, encoding: .utf8) })
            else {
                store.recordSignInFailure(SignInError.missingIdentityToken)
                return
            }
            let displayName = credential.fullName
                .map { PersonNameComponentsFormatter.localizedString(from: $0, style: .default) }
                .flatMap { $0.isEmpty ? nil : $0 }
            Task { await store.signIn(idToken: idToken, rawNonce: nonce, displayName: displayName) }
        case .failure(let error):
            store.recordSignInFailure(error)
        }
    }
}

private enum SignInError: Error {
    /// Apple returned a credential with no usable identity token — never observed in practice,
    /// but `credential.identityToken` is optional, so there's a failure path to report.
    case missingIdentityToken
    /// `onCompletion` fired without a preceding `onRequest` on this view instance — never
    /// observed in practice, but reported rather than left as a silent stuck state.
    case missingRequestNonce
}
