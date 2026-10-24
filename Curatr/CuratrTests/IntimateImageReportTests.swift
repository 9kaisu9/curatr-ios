import XCTest
@testable import Curatr

/// An intimate image Report (CONTEXT.md, Report; UK Online Safety Act s.20A): everything a valid one
/// needs, and nothing more.
final class IntimateImageReportTests: XCTestCase {
    func testItNeedsWhoIsShownAnAddressAndTheDeclarationsButNoAccount() {
        var draft = IntimateImageReportDraft()
        XCTAssertEqual(draft.issues, [.noSubjectRole, .noEmail, .notDeclared])

        draft.subjectRole = .actingForSubject
        draft.email = "  me@example.com "
        draft.declared = true

        XCTAssertEqual(draft.issues, [], "an account of the problem is optional")
        XCTAssertEqual(draft.trimmedEmail, "me@example.com")
    }

    func testItIsNeverOnTheOrdinaryFormsPicker() {
        XCTAssertFalse(ReportCategory.pickable.contains(.intimateImage))
        XCTAssertEqual(ReportCategory(rawValue: "intimate_image"), .intimateImage, "a notice carrying it still reads")
    }

    func testTheFakeRecordsItAgainstTheEntryWithItsAddress() async throws {
        let repository = FakeModerationRepository()
        let entryID = EntryID(rawValue: UUID())
        let listID = ListID()
        var draft = IntimateImageReportDraft()
        draft.subjectRole = .subject
        draft.email = "me@example.com"
        draft.declared = true

        _ = try await repository.submitIntimateImageReport(draft, about: entryID, in: listID)

        let submitted = await repository.submitted
        XCTAssertEqual(submitted.first?.category, .intimateImage)
        XCTAssertEqual(submitted.first?.subject, .entry(entryID, in: listID))
    }

    func testAHeldEntryReadsAsHeldAndAnOlderBackendsAsNot() throws {
        let held = #"{"id": "3f1c2a9e-7b4d-4e8a-9c21-5d6e7f8a9b0c", "name": "One", "rating": null, "values": [], "held": true}"#
        let older = #"{"id": "3f1c2a9e-7b4d-4e8a-9c21-5d6e7f8a9b0c", "name": "One", "rating": null, "values": []}"#

        XCTAssertTrue(try JSONDecoder().decode(LoadedEntry.self, from: Data(held.utf8)).entry.isHeld)
        XCTAssertFalse(try JSONDecoder().decode(LoadedEntry.self, from: Data(older.utf8)).entry.isHeld)
    }
}
