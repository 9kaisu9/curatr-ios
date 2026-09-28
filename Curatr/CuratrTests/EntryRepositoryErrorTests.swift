import Supabase
import XCTest
@testable import Curatr

final class EntryRepositoryErrorTests: XCTestCase {
    func testClassifyReturnsEntryCapReachedForPostgrestCT001() {
        let error = PostgrestError(code: "CT001", message: "entry_cap_reached")
        XCTAssertEqual(EntryRepositoryError.classify(error), .entryCapReached)
    }

    func testClassifyReturnsSaveFailedForOtherPostgrestErrors() {
        let error = PostgrestError(code: "42501", message: "new row violates row-level security policy")
        XCTAssertEqual(EntryRepositoryError.classify(error), .saveFailed)
    }

    func testClassifyReturnsSaveFailedForAnUnrelatedError() {
        struct StubError: Error {}
        XCTAssertEqual(EntryRepositoryError.classify(StubError()), .saveFailed)
    }

    func testEachCaseHasADistinctMessage() {
        XCTAssertNotEqual(
            EntryRepositoryError.entryCapReached.errorDescription,
            EntryRepositoryError.saveFailed.errorDescription
        )
    }

    func testEntryCapMessageNeverMentionsPlanOrUsage() {
        let message = EntryRepositoryError.entryCapReached.errorDescription ?? ""
        XCTAssertFalse(message.localizedCaseInsensitiveContains("plan"))
        XCTAssertFalse(message.localizedCaseInsensitiveContains("usage"))
    }
}
