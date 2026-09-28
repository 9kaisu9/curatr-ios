import CryptoKit
import Foundation
import Supabase
@testable import Curatr

/// Support for `CuratrIntegrationTests`: everything needed to talk to the same local
/// `supabase start` instance `SupabaseConfig` points the app at, without a real Sign in with
/// Apple round trip. Local-dev-only constants below (the JWT secret, the service-role key) are
/// exactly what `supabase start` prints on every run of this project — not secrets in any
/// project-specific sense, same as `SupabaseConfig.anonKey`.
enum IntegrationTestSupport {
    /// `owner@example.com` in `supabase/seed.sql` — owns the seeded List `SeededEntryFixtures`
    /// points at.
    static let ownerAccountID = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
    /// `other@example.com` in `supabase/seed.sql` — owns nothing, used to exercise the
    /// cross-account rejection path.
    static let otherAccountID = UUID(uuidString: "22222222-2222-2222-2222-222222222222")!

    private static let localJWTSecret = "super-secret-jwt-token-with-at-least-32-characters-long"

    private static let serviceRoleKey =
        "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZS1kZW1vIiwicm9sZSI6InNlcnZpY2Vfcm9sZSIsImV4cCI6MTk4MzgxMjk5Nn0.EGIM96RAZx35lJzdJsyH-qQwv8Hdp7fsn3W0YpN81IU"

    /// An `AccountSession` for `accountID`, authenticated with a JWT this suite signs itself
    /// using the local stack's well-known dev secret — RLS's `auth.uid()` accepts it exactly as
    /// it would a token issued by a real sign-in, since Postgres only ever checks the signature.
    static func accountSession(for accountID: UUID) -> AccountSession {
        AccountSession(accountID: AccountID(rawValue: accountID), accessToken: signedJWT(sub: accountID))
    }

    /// Bypasses RLS entirely (the `service_role` key), for seeding/asserting/cleaning up test data
    /// in tables — `list`, `field`, `app_config` — a normal `authenticated` client can't touch.
    static let serviceRoleClient = SupabaseClient(supabaseURL: SupabaseConfig.url, supabaseKey: serviceRoleKey)

    private static func signedJWT(sub: UUID) -> String {
        let header = base64URLEncode(Data(#"{"alg":"HS256","typ":"JWT"}"#.utf8))
        let expiry = Int(Date().addingTimeInterval(3600).timeIntervalSince1970)
        let payload = base64URLEncode(
            Data(
                #"{"sub":"\#(sub.uuidString.lowercased())","role":"authenticated","aud":"authenticated","exp":\#(expiry)}"#
                    .utf8
            )
        )
        let signingInput = "\(header).\(payload)"
        let signature = HMAC<SHA256>.authenticationCode(for: Data(signingInput.utf8), using: SymmetricKey(data: Data(localJWTSecret.utf8)))
        return "\(signingInput).\(base64URLEncode(Data(signature)))"
    }

    private static func base64URLEncode(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}
