import XCTest
@testable import Curatr

final class FakeModerationRepositoryTests: XCTestCase {
    private let listID = ListID()
    private let entryID = EntryID()

    func testASentReportIsRecordedWithItsSubject() async throws {
        let repository = FakeModerationRepository()

        _ = try await repository.submitReport(
            ReportDraft(category: .harassment, details: " Insults someone. "),
            about: .entry(entryID, in: listID)
        )

        let submitted = await repository.submitted
        XCTAssertEqual(submitted, [FakeModerationRepository.Submitted(
            subject: .entry(entryID, in: listID),
            category: .harassment,
            details: "Insults someone."
        )])
    }

    func testAProfileIsReportedByItsHandle() async throws {
        let repository = FakeModerationRepository()

        _ = try await repository.submitReport(
            ReportDraft(category: .harassment, details: "The name is a slur."),
            about: .profile(handle: "kaisu")
        )

        let submitted = await repository.submitted
        XCTAssertEqual(submitted.map(\.subject), [.profile(handle: "kaisu")])
    }

    func testAnIncompleteReportIsNotSent() async {
        let repository = FakeModerationRepository()

        do {
            _ = try await repository.submitReport(ReportDraft(), about: .list(listID))
            XCTFail("expected a failure")
        } catch {
            XCTAssertEqual(error as? ModerationRepositoryError, .saveFailed)
        }
        let submitted = await repository.submitted
        XCTAssertEqual(submitted, [])
    }

    func testAReportTakesAnEmailAddressOnce() async throws {
        let repository = FakeModerationRepository()
        let reportID = try await repository.submitReport(
            ReportDraft(category: .other, details: "Spam."),
            about: .list(listID)
        )

        do {
            try await repository.addEmail("not an address", to: reportID)
            XCTFail("expected a failure")
        } catch {
            XCTAssertEqual(error as? ModerationRepositoryError, .invalidEmail)
        }

        try await repository.addEmail("reporter@example.com", to: reportID)

        do {
            try await repository.addEmail("someone@example.com", to: reportID)
            XCTFail("expected a failure")
        } catch {
            XCTAssertEqual(error as? ModerationRepositoryError, .notFound)
        }
    }

    func testNoticesAreWhateverItWasGiven() async throws {
        let notices = ModerationNotices(quarantine: .illegal, heldLists: [:])
        let repository = FakeModerationRepository(notices: notices)

        let loaded = try await repository.loadNotices()
        XCTAssertEqual(loaded, notices)
    }
}
