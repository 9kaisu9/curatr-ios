import Foundation
import Supabase

/// Where Curatr's Supabase project lives. Defaults to the local `supabase start` instance, whose
/// values are the fixed defaults `supabase/config.toml` produces — not secrets.
///
/// Both values can be overridden at build time, so pointing a build at a deployed project needs no
/// source edit and commits no project-specific key:
///
/// ```
/// xcodebuild -scheme "Curatr Real Backend" -configuration "Debug Real Backend" \
///   CURATR_SUPABASE_URL=https://<project-ref>.supabase.co \
///   CURATR_SUPABASE_ANON_KEY=<that project's anon key> ...
/// ```
///
/// An override matters most on a physical device, where the default `127.0.0.1` resolves to the
/// phone itself and so reaches nothing. Reaching a real backend from a device also needs the
/// migrations and `supabase/seed.sql` applied there, `extract-entry` deployed, and
/// `ANTHROPIC_API_KEY` set as a project secret — see #75.
enum SupabaseConfig {
    /// The local `supabase start` API URL.
    private static let localURL = URL(string: "http://127.0.0.1:54321")!

    /// The demo anon key `supabase start` prints for a freshly-initialized project (this repo's
    /// `supabase/config.toml` doesn't override the local JWT secret, so it's stable here).
    private static let localAnonKey =
        "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZS1kZW1vIiwicm9sZSI6ImFub24iLCJleHAiOjE5ODM4MTI5OTZ9.CRXP1A7WOeoJeXxjNni43kdQwgnWNReilDMblYTn_I0"

    static let url = infoPlistValue(for: "SupabaseURL").flatMap(URL.init(string:)) ?? localURL

    static let anonKey = infoPlistValue(for: "SupabaseAnonKey") ?? localAnonKey

    static let client = SupabaseClient(supabaseURL: url, supabaseKey: anonKey)

    /// `nil` rather than `""` when the build setting behind the key was left unset, so the local
    /// defaults above take over instead of a blank URL reaching nothing.
    private static func infoPlistValue(for key: String) -> String? {
        guard let value = Bundle.main.object(forInfoDictionaryKey: key) as? String else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
