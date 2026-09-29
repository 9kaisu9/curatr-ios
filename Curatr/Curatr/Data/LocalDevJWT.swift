#if DEBUG
import CryptoKit
import Foundation

/// Signs a JWT the local `supabase start` stack will accept as `role: authenticated`, `sub:
/// accountID` — using the well-known local dev JWT secret `supabase start` prints on every run of
/// this project (not a secret in any project-specific sense, same as `SupabaseConfig.anonKey`).
/// DEBUG-only: never compiled into a Release build, and only ever useful against a local Supabase
/// instance to begin with. Shared by `AuthSessionStore.skipSignInForDebugPreview()` and
/// `CuratrIntegrationTests`' `IntegrationTestSupport`, so there's exactly one place this signing
/// logic lives.
enum LocalDevJWT {
    static func accessToken(
        for accountID: UUID,
        secret: String = "super-secret-jwt-token-with-at-least-32-characters-long"
    ) -> String {
        let header = base64URLEncode(Data(#"{"alg":"HS256","typ":"JWT"}"#.utf8))
        let expiry = Int(Date().addingTimeInterval(3600).timeIntervalSince1970)
        let payload = base64URLEncode(
            Data(
                #"{"sub":"\#(accountID.uuidString.lowercased())","role":"authenticated","aud":"authenticated","exp":\#(expiry)}"#
                    .utf8
            )
        )
        let signingInput = "\(header).\(payload)"
        let signature = HMAC<SHA256>.authenticationCode(
            for: Data(signingInput.utf8),
            using: SymmetricKey(data: Data(secret.utf8))
        )
        return "\(signingInput).\(base64URLEncode(Data(signature)))"
    }

    private static func base64URLEncode(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
#endif
