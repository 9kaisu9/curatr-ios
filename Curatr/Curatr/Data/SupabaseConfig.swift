import Foundation
import Supabase

/// Where Curatr's Supabase project lives. Today this is the local `supabase start` instance
/// only — #62's spec is tested against Postgres seeded directly, not a deployed project — so
/// these are the fixed local-dev defaults `supabase/config.toml` produces, not a secret. Wiring a
/// deployed project in behind a build configuration is out of scope for #64.
enum SupabaseConfig {
    static let url = URL(string: "http://127.0.0.1:54321")!

    /// The demo anon key `supabase start` prints for a freshly-initialized project (this repo's
    /// `supabase/config.toml` doesn't override the local JWT secret, so it's stable here).
    static let anonKey =
        "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZS1kZW1vIiwicm9sZSI6ImFub24iLCJleHAiOjE5ODM4MTI5OTZ9.CRXP1A7WOeoJeXxjNni43kdQwgnWNReilDMblYTn_I0"

    static let client = SupabaseClient(supabaseURL: url, supabaseKey: anonKey)
}
