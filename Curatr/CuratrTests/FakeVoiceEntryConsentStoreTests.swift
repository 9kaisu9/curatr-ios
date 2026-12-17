import XCTest
@testable import Curatr

final class FakeVoiceEntryConsentStoreTests: XCTestCase {
    func testStatusIsNilForAnAccountThatHasNeverDecided() async throws {
        let store = FakeVoiceEntryConsentStore()

        let status = try await store.status(for: AccountID(rawValue: UUID()))

        XCTAssertNil(status)
    }

    func testStatusReturnsASeededDecision() async throws {
        let accountID = AccountID(rawValue: UUID())
        let store = FakeVoiceEntryConsentStore(statusesByAccountID: [accountID: .accepted])

        let status = try await store.status(for: accountID)

        XCTAssertEqual(status, .accepted)
    }

    func testRecordDecisionIsReflectedByASubsequentStatusCall() async throws {
        let accountID = AccountID(rawValue: UUID())
        let store = FakeVoiceEntryConsentStore()

        try await store.recordDecision(.declined, for: accountID)

        let status = try await store.status(for: accountID)
        XCTAssertEqual(status, .declined)
        let recorded = await store.recordedDecisions
        XCTAssertEqual(recorded.count, 1)
        XCTAssertEqual(recorded[0].accountID, accountID)
        XCTAssertEqual(recorded[0].status, .declined)
    }

    func testStatusThrowsAScriptedError() async throws {
        struct StubError: Error {}
        let store = FakeVoiceEntryConsentStore(statusError: StubError())

        do {
            _ = try await store.status(for: AccountID(rawValue: UUID()))
            XCTFail("Expected status to throw")
        } catch is StubError {
            // expected
        }
    }

    func testRecordDecisionThrowsAScriptedErrorAndDoesNotRecord() async throws {
        struct StubError: Error {}
        let accountID = AccountID(rawValue: UUID())
        let store = FakeVoiceEntryConsentStore(recordError: StubError())

        do {
            try await store.recordDecision(.accepted, for: accountID)
            XCTFail("Expected recordDecision to throw")
        } catch is StubError {
            // expected
        }
        let recorded = await store.recordedDecisions
        XCTAssertTrue(recorded.isEmpty)
        let status = try await store.status(for: accountID)
        XCTAssertNil(status)
    }

    // MARK: One consent for Voice Entry and Describe a List (#245)

    func testAnAcceptanceOfTheOldWordingDoesntCoverListProposals() async throws {
        let accountID = AccountID(rawValue: UUID())
        let store = FakeVoiceEntryConsentStore(
            statusesByAccountID: [accountID: .accepted],
            acceptedEarlierWording: [accountID]
        )

        let covers = try await store.coversListProposals(for: accountID)
        let status = try await store.status(for: accountID)
        XCTAssertFalse(covers)
        XCTAssertEqual(status, .accepted, "it still allows Voice Entry")
    }

    func testAcceptingTheNewWordingCoversListProposals() async throws {
        let accountID = AccountID(rawValue: UUID())
        let store = FakeVoiceEntryConsentStore(
            statusesByAccountID: [accountID: .accepted],
            acceptedEarlierWording: [accountID]
        )

        try await store.recordDecision(.accepted, for: accountID)

        let covers = try await store.coversListProposals(for: accountID)
        XCTAssertTrue(covers)
    }

    func testDecliningOrNeverDecidingCoversNothing() async throws {
        let declined = AccountID(rawValue: UUID())
        let store = FakeVoiceEntryConsentStore(statusesByAccountID: [declined: .declined])

        let coversDeclined = try await store.coversListProposals(for: declined)
        let coversUndecided = try await store.coversListProposals(for: AccountID(rawValue: UUID()))
        XCTAssertFalse(coversDeclined)
        XCTAssertFalse(coversUndecided)
    }
}
