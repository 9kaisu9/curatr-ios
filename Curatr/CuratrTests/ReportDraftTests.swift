import XCTest
@testable import Curatr

final class ReportDraftTests: XCTestCase {
    func testABlankReportNeedsACategoryAndAnAccountOfTheProblem() {
        XCTAssertEqual(ReportDraft().issues, [.noCategory, .noDetails])
    }

    func testWhitespaceIsNoAccountOfTheProblem() {
        let draft = ReportDraft(category: .harassment, details: "  \n ")

        XCTAssertEqual(draft.issues, [.noDetails])
    }

    func testAnAccountOfTheProblemHasAMaximumLength() {
        let draft = ReportDraft(category: .other, details: String(repeating: "a", count: ReportDraft.maxDetailsLength + 1))

        XCTAssertEqual(draft.issues, [.detailsTooLong])
    }

    func testAReportWithBothIsReadyToSendTrimmed() {
        let draft = ReportDraft(category: .illegal, details: "  Sells something illegal. ")

        XCTAssertEqual(draft.issues, [])
        XCTAssertEqual(draft.trimmedDetails, "Sells something illegal.")
    }

    func testEveryCategoryIsNamedAsTheBackendNamesIt() {
        XCTAssertEqual(
            ReportCategory.allCases.map(\.rawValue),
            ["sexual_content", "violence_or_hate", "harassment", "illegal", "other", "intimate_image"]
        )
    }
}

final class ReportSubjectTests: XCTestCase {
    func testTheFormNamesWhatsBeingReported() {
        XCTAssertEqual(ReportSubject.list(ListID()).noun, "List")
        XCTAssertEqual(ReportSubject.entry(EntryID(), in: ListID()).noun, "Entry")
        XCTAssertEqual(ReportSubject.profile(handle: "kaisu").noun, "Profile")
    }

    func testAProfilesReportIsAboutWhatsOnThePageItself() {
        XCTAssertTrue(ReportSubject.profile(handle: "kaisu").prompt.contains("its name, Handle, picture or bio"))
        XCTAssertFalse(ReportSubject.list(ListID()).prompt.contains("Handle"))
    }
}
