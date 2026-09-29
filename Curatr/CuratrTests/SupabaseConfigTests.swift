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
