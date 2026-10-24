import XCTest
@testable import Curatr

/// The Children's code surfaces (#194): who sees what, said at the moment it happens, and every
/// data right one tap from the Account's own Profile.
final class PrivacySurfacesTests: XCTestCase {
    func testACopyRequestIsAnEmailToSupportNamingTheAccount() throws {
        let components = try XCTUnwrap(URLComponents(url: YourData.copyRequest(handle: "kaisu"), resolvingAgainstBaseURL: false))

        XCTAssertEqual(components.scheme, "mailto")
        XCTAssertEqual(components.path, "support@getcuratr.app")
        XCTAssertEqual(components.queryItems?.first { $0.name == "subject" }?.value, "Request a copy of my data")
        XCTAssertTrue(components.queryItems?.first { $0.name == "body" }?.value?.contains("@kaisu") == true)
    }

    func testAComplaintIsAnEmailToSupportEvenWithoutAHandle() throws {
        let components = try XCTUnwrap(URLComponents(url: YourData.complaint(handle: nil), resolvingAgainstBaseURL: false))

        XCTAssertEqual(components.path, "support@getcuratr.app")
        XCTAssertEqual(components.queryItems?.first { $0.name == "subject" }?.value, "Complaint about how Curatr uses my data")
        XCTAssertFalse(components.queryItems?.first { $0.name == "body" }?.value?.contains("@") == true)
    }

    func testWatchingOrJoiningSaysTheOwnerWillSee() {
        let owner = ProfileSummary(handle: "mia", displayName: "Mia")

        XCTAssertEqual(SharedListPreviewView.identityNotice(joining: false, owner: owner), "Mia will see that you're watching.")
        XCTAssertEqual(SharedListPreviewView.identityNotice(joining: true, owner: nil), "The owner will see that you've joined.")
    }

    func testWithdrawingVoiceEntryRecordsADecline() async throws {
        let store = FakeVoiceEntryConsentStore()
        let accountID = AccountID(rawValue: UUID())
        try await store.recordDecision(.accepted, for: accountID)
        let access = VoiceEntryConsentAccess(store: store, accountID: accountID)

        try await access.withdraw()

        let status = try await access.status()
        XCTAssertEqual(status, .declined)
    }
}
