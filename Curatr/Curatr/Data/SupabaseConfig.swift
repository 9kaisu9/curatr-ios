import Foundation
import Supabase

/// Where Curatr's Supabase project lives.
///
/// Both values come from build settings, surfaced through `Info.plist` (see `project.yml`), so
/// pointing a build at a deployed project needs no source edit:
///
/// - `Curatr/Supabase.xcconfig` is the standing answer — fill it in once and every configuration
///   picks it up, so nothing depends on remembering an `xcodebuild` argument (#79).
/// - A command-line setting still wins over the file, for a one-off build against a scratch
///   project:
///
///   ```
///   xcodebuild -scheme "Curatr Real Backend" -configuration "Debug Real Backend" \
///     CURATR_SUPABASE_URL=https://<project-ref>.supabase.co \
///     CURATR_SUPABASE_ANON_KEY=<that project's anon key> ...
///   ```
///
/// With neither supplied, a DEBUG build falls back to the local `supabase start` instance, whose
/// values are the fixed defaults `supabase/config.toml` produces — not secrets. A Release build has
/// no such fallback and traps at launch instead: it is the configuration that ships, and the
/// failure it would otherwise hide is silent (a build that signs in for real, then persists
/// everything to a `127.0.0.1` that resolves to the phone itself and reaches nothing).
///
/// Reaching a real backend also needs the migrations and `supabase/seed.sql` applied there,
/// `extract-entry` and `transcribe-audio` deployed, and the provider keys set as project
/// secrets — see #75.
enum SupabaseConfig {
    /// A resolved Supabase project: somewhere to reach, and the publishable key to reach it with.
    struct Endpoint: Equatable {
        let url: URL
        let anonKey: String
    }

    /// Why a build's Supabase endpoint couldn't be settled. Every case is a build-configuration
    /// mistake rather than anything a user can cause or recover from, which is why the app traps on
    /// one rather than surfacing it.
    enum EndpointResolutionError: Error, Equatable, CustomStringConvertible {
        case missingURL
        case missingAnonKey
        case invalidURL(String)

        var description: String {
            switch self {
            case .missingURL:
                "no Supabase URL: set CURATR_SUPABASE_URL in Curatr/Supabase.xcconfig"
            case .missingAnonKey:
                "no Supabase anon key: set CURATR_SUPABASE_ANON_KEY in Curatr/Supabase.xcconfig"
            case .invalidURL(let value):
                """
                CURATR_SUPABASE_URL is not an absolute http(s) URL: "\(value)" \
                (expected something like https://<project-ref>.supabase.co)
                """
            }
        }
    }

    /// The local `supabase start` API URL.
    private static let localURL = URL(string: "http://127.0.0.1:54321")!

    /// The demo anon key `supabase start` prints for a freshly-initialized project (this repo's
    /// `supabase/config.toml` doesn't override the local JWT secret, so it's stable here).
    private static let localAnonKey =
        "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZS1kZW1vIiwicm9sZSI6ImFub24iLCJleHAiOjE5ODM4MTI5OTZ9.CRXP1A7WOeoJeXxjNni43kdQwgnWNReilDMblYTn_I0"

    /// Present only where falling back to a machine-local stack is a sane default. A Release build
    /// is the one configuration where it isn't: see the type's documentation.
    private static let localFallback: Endpoint? = {
        #if DEBUG
        Endpoint(url: localURL, anonKey: localAnonKey)
        #else
        nil
        #endif
    }()

    private static let endpoint: Endpoint = {
        do {
            return try resolveEndpoint(
                url: infoPlistValue(for: "SupabaseURL"),
                anonKey: infoPlistValue(for: "SupabaseAnonKey"),
                fallback: localFallback
            )
        } catch {
            fatalError("Curatr's Supabase project is not configured — \(error)")
        }
    }()

    static var url: URL { endpoint.url }

    static var anonKey: String { endpoint.anonKey }

    static let client = makeClient(url: url, anonKey: anonKey)

    /// The client that owns the app's one auth session. It hands over the stored session as it is and
    /// renews it afterwards, rather than renewing first: an access token lasts an hour, so renewing
    /// first signed out everyone who opened the app offline after that.
    static func makeClient(
        url: URL,
        anonKey: String,
        storage: any AuthLocalStorage = AuthClient.Configuration.defaultLocalStorage,
        session: URLSession = .shared
    ) -> SupabaseClient {
        SupabaseClient(
            supabaseURL: url,
            supabaseKey: anonKey,
            options: SupabaseClientOptions(
                auth: .init(storage: storage, emitLocalSessionAsInitialSession: true),
                global: .init(session: session)
            )
        )
    }

    /// Settles which project a build talks to. Takes the raw overrides and the fallback as
    /// arguments so both sides of the Release/DEBUG split are reachable from a test.
    ///
    /// Blank values count as absent, because an unset build setting arrives as an empty string
    /// rather than a missing `Info.plist` key. A *partial* override is an error rather than a
    /// fallback, though: a URL without its key would reach the deployed project and be refused,
    /// which reads as a backend outage instead of a build mistake.
    static func resolveEndpoint(
        url rawURL: String?,
        anonKey rawAnonKey: String?,
        fallback: Endpoint?
    ) throws -> Endpoint {
        let rawURL = nonBlank(rawURL)
        let rawAnonKey = nonBlank(rawAnonKey)

        if rawURL == nil, rawAnonKey == nil, let fallback {
            return fallback
        }

        guard let rawURL else { throw EndpointResolutionError.missingURL }
        guard let rawAnonKey else { throw EndpointResolutionError.missingAnonKey }
        guard let url = URL(string: rawURL),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host(), !host.isEmpty
        else {
            throw EndpointResolutionError.invalidURL(rawURL)
        }

        return Endpoint(url: url, anonKey: rawAnonKey)
    }

    /// `nil` rather than `""` when the build setting behind the key was left unset, so the local
    /// defaults above take over instead of a blank URL reaching nothing.
    private static func infoPlistValue(for key: String) -> String? {
        nonBlank(Bundle.main.object(forInfoDictionaryKey: key) as? String)
    }

    private static func nonBlank(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty
        else { return nil }
        return trimmed
    }
}
