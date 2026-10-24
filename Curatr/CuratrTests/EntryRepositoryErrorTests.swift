import Supabase
import XCTest
@testable import Curatr

final class EntryRepositoryErrorTests: XCTestCase {
    func testClassifyReturnsEntryCapReachedForPostgrestCT001() {
        let error = PostgrestError(code: "CT001", message: "entry_cap_reached")
        XCTAssertEqual(EntryRepositoryError.classify(error, otherwise: .saveFailed), .entryCapReached)
    }

    func testClassifyReturnsEntryNotFoundForPostgrestCT005() {
        let error = PostgrestError(code: "CT005", message: "no Entry for this Account")
        XCTAssertEqual(EntryRepositoryError.classify(error, otherwise: .deleteFailed), .entryNotFound)
    }

    func testClassifyFallsBackToTheCallersOwnFailure() {
        struct StubError: Error {}
        XCTAssertEqual(EntryRepositoryError.classify(StubError(), otherwise: .loadFailed), .loadFailed)
    }

    func testClassifyReturnsSaveFailedForOtherPostgrestErrors() {
        let error = PostgrestError(code: "42501", message: "new row violates row-level security policy")
        XCTAssertEqual(EntryRepositoryError.classify(error, otherwise: .saveFailed), .saveFailed)
    }

    func testClassifyReturnsSaveFailedForAnUnrelatedError() {
        struct StubError: Error {}
        XCTAssertEqual(EntryRepositoryError.classify(StubError(), otherwise: .saveFailed), .saveFailed)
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

    func testClassifyReturnsAccountQuarantinedForPostgrestCT012() {
        let error = PostgrestError(code: "CT012", message: "this Account is in Quarantine")
        XCTAssertEqual(EntryRepositoryError.classify(error, otherwise: .saveFailed), .accountQuarantined)
    }

    func testClassifyReturnsAccountRemovedForPostgrestCT018() {
        let error = PostgrestError(code: "CT018", message: "this Account has been removed")
        XCTAssertEqual(EntryRepositoryError.classify(error, otherwise: .saveFailed), .accountRemoved)
        XCTAssertEqual(EntryRepositoryError.accountRemoved.errorDescription, ModerationNotice.removedWriteMessage)
    }

    func testClassifyReturnsAccountBeingDeletedForPostgrestCT016() {
        let error = PostgrestError(code: "CT016", message: "this Account is being deleted")
        XCTAssertEqual(EntryRepositoryError.classify(error, otherwise: .saveFailed), .accountBeingDeleted)
    }
}
