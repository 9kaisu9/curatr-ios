import XCTest
@testable import Curatr

/// `CURATR_SUPABASE_URL`/`CURATR_SUPABASE_ANON_KEY` are unset in a plain test build, so the
/// `SupabaseURL`/`SupabaseAnonKey` Info.plist keys resolve to empty strings rather than being
/// absent. These cover that specific shape: an empty override must fall back to the local
/// `supabase start` defaults, because a blank URL would silently reach nothing at all.
final class SupabaseConfigTests: XCTestCase {
    func testFallsBackToTheLocalStackWhenNoOverrideIsBuiltIn() {
        XCTAssertEqual(SupabaseConfig.url.absoluteString, "http://127.0.0.1:54321")
    }

    func testFallsBackToTheLocalAnonKeyWhenNoOverrideIsBuiltIn() {
        XCTAssertFalse(SupabaseConfig.anonKey.isEmpty)
        // The local demo key is a JWT; a passed-through empty build setting would not be.
        XCTAssertEqual(SupabaseConfig.anonKey.split(separator: ".").count, 3)
    }

    /// Guards the reason `infoPlistValue` returns `nil` for blank values instead of `""`.
    func testAnEmptyInfoPlistValueIsTreatedAsAbsent() {
        let key = "SupabaseURL"
        let raw = Bundle.main.object(forInfoDictionaryKey: key) as? String

        // Precondition for this suite: the test host really does carry the key, and it really is
        // blank. If either stops being true the two tests above would pass for the wrong reason.
        XCTAssertNotNil(raw, "expected the \(key) key to be present but empty in a test build")
        XCTAssertEqual(raw?.trimmingCharacters(in: .whitespacesAndNewlines), "")
    }
}

/// `resolveEndpoint` is the seam #79 needed: the fallback to the local stack is a passed-in
/// argument rather than something baked in, so both halves of the Release/DEBUG split are
/// exercised here from a DEBUG test build. A Release build passes `fallback: nil`, and these are
/// what say what that does — the bug was a Release build silently resolving to `127.0.0.1`,
/// shipping a data layer that reaches nothing.
final class SupabaseEndpointResolutionTests: XCTestCase {
    private let local = SupabaseConfig.Endpoint(
        url: URL(string: "http://127.0.0.1:54321")!,
        anonKey: "local.anon.key"
    )

    func testAnOverriddenURLAndKeyWin() throws {
        let endpoint = try SupabaseConfig.resolveEndpoint(
            url: "https://abc.supabase.co",
            anonKey: "deployed.anon.key",
            fallback: local
        )

        XCTAssertEqual(endpoint.url.absoluteString, "https://abc.supabase.co")
        XCTAssertEqual(endpoint.anonKey, "deployed.anon.key")
    }

    func testAnOverrideWinsEvenWithNoFallbackAvailable() throws {
        let endpoint = try SupabaseConfig.resolveEndpoint(
            url: "https://abc.supabase.co",
            anonKey: "deployed.anon.key",
            fallback: nil
        )

        XCTAssertEqual(endpoint.url.absoluteString, "https://abc.supabase.co")
    }

    func testBlankOverridesFallBackToTheLocalStack() throws {
        let endpoint = try SupabaseConfig.resolveEndpoint(url: "  ", anonKey: "\n", fallback: local)

        XCTAssertEqual(endpoint.url, local.url)
        XCTAssertEqual(endpoint.anonKey, local.anonKey)
    }

    func testAMissingURLWithNoFallbackIsAnError() {
        XCTAssertThrowsError(
            try SupabaseConfig.resolveEndpoint(url: nil, anonKey: "deployed.anon.key", fallback: nil)
        ) { error in
            XCTAssertEqual(error as? SupabaseConfig.EndpointResolutionError, .missingURL)
        }
    }

    func testAMissingAnonKeyWithNoFallbackIsAnError() {
        XCTAssertThrowsError(
            try SupabaseConfig.resolveEndpoint(url: "https://abc.supabase.co", anonKey: " ", fallback: nil)
        ) { error in
            XCTAssertEqual(error as? SupabaseConfig.EndpointResolutionError, .missingAnonKey)
        }
    }

    /// A typo'd URL must not quietly become the local fallback: that's the same silent-wrong-target
    /// failure #79 is about, just from a different cause. `URL(string:)` alone won't catch these —
    /// it happily parses both of them — so the check is scheme plus host, not parseability.
    func testAHostlessURLIsAnErrorEvenWhenAFallbackExists() {
        XCTAssertThrowsError(
            try SupabaseConfig.resolveEndpoint(url: "http://  ", anonKey: "k", fallback: local)
        ) { error in
            XCTAssertEqual(error as? SupabaseConfig.EndpointResolutionError, .invalidURL("http://"))
        }
    }

    /// The shape an xcconfig actually produces when a URL is typed literally into it: everything
    /// from `//` onwards is read as a comment, leaving the scheme alone. Worth its own test because
    /// it's the failure most likely to reach a real build.
    func testASchemeOnlyURLFromATruncatedXcconfigValueIsAnError() {
        XCTAssertThrowsError(
            try SupabaseConfig.resolveEndpoint(url: "https:", anonKey: "k", fallback: local)
        ) { error in
            XCTAssertEqual(error as? SupabaseConfig.EndpointResolutionError, .invalidURL("https:"))
        }
    }

    func testASchemelessURLIsAnErrorEvenWhenAFallbackExists() {
        XCTAssertThrowsError(
            try SupabaseConfig.resolveEndpoint(url: "abc.supabase.co", anonKey: "k", fallback: local)
        ) { error in
            XCTAssertEqual(
                error as? SupabaseConfig.EndpointResolutionError,
                .invalidURL("abc.supabase.co")
            )
        }
    }

    /// Half-configured is a mistake, not a reason to fall back: a URL without its key would reach
    /// the deployed project and be refused, which reads as a backend outage rather than a build
    /// misconfiguration.
    func testAURLWithoutItsKeyIsAnErrorEvenWhenAFallbackExists() {
        XCTAssertThrowsError(
            try SupabaseConfig.resolveEndpoint(url: "https://abc.supabase.co", anonKey: nil, fallback: local)
        ) { error in
            XCTAssertEqual(error as? SupabaseConfig.EndpointResolutionError, .missingAnonKey)
        }
    }

    func testAKeyWithoutItsURLIsAnErrorEvenWhenAFallbackExists() {
        XCTAssertThrowsError(
            try SupabaseConfig.resolveEndpoint(url: nil, anonKey: "deployed.anon.key", fallback: local)
        ) { error in
            XCTAssertEqual(error as? SupabaseConfig.EndpointResolutionError, .missingURL)
        }
    }

    /// The message is what a developer sees when a Release build traps at launch, so it has to name
    /// both build settings rather than just saying something is missing.
    func testTheErrorNamesTheBuildSettingToSet() {
        XCTAssertTrue(
            SupabaseConfig.EndpointResolutionError.missingURL.description
                .contains("CURATR_SUPABASE_URL")
        )
        XCTAssertTrue(
            SupabaseConfig.EndpointResolutionError.missingAnonKey.description
                .contains("CURATR_SUPABASE_ANON_KEY")
        )
    }
}
