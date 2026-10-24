import Supabase
import XCTest
@testable import Curatr

/// Covers the pure mapping between the Report and moderation RPCs and their models. The RPCs
/// themselves — who may report what, nobody reading a Report back, Quarantine's write blocks — are
/// covered at the SQL level by `supabase/tests/database/report_and_quarantine.test.sql`.
final class SupabaseModerationRepositoryTests: XCTestCase {
    func testAReportIsSentUnderTheRPCsArgumentNames() throws {
        let listID = UUID()
        let entryID = UUID()
        let params = SubmitReportParams(
            listID: ListID(rawValue: listID),
            entryID: EntryID(rawValue: entryID),
            category: .violenceOrHate,
            details: "Threatens someone."
        )

        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(params)) as? [String: String]

        XCTAssertEqual(json, [
            "p_list_id": listID.uuidString,
            "p_entry_id": entryID.uuidString,
            "p_category": "violence_or_hate",
            "p_details": "Threatens someone.",
        ])
    }

    func testAReportOnAWholeListSendsNoEntry() throws {
        let params = SubmitReportParams(listID: ListID(), entryID: nil, category: .other, details: "Spam.")

        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(params)) as? [String: Any]

        XCTAssertTrue(json?["p_entry_id"] is NSNull)
    }

    func testAProfilesReportIsSentByHandleUnderTheRPCsArgumentNames() throws {
        let params = SubmitProfileReportParams(handle: "kaisu", category: .harassment, details: "The name is a slur.")

        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(params)) as? [String: String]

        XCTAssertEqual(json, [
            "p_handle": "kaisu",
            "p_category": "harassment",
            "p_details": "The name is a slur.",
        ])
    }

    func testNoticesReadTheQuarantineAndEachHeldList() throws {
        let heldListID = UUID()
        let json = """
        {"quarantine": {"category": "harassment"},
         "held_lists": [{"list_id": "\(heldListID)", "category": "sexual_content"}]}
        """

        let notices = try JSONDecoder().decode(LoadedModerationNotices.self, from: Data(json.utf8)).notices

        XCTAssertEqual(notices, ModerationNotices(
            quarantine: .harassment,
            heldLists: [ListID(rawValue: heldListID): .sexualContent]
        ))
    }

    func testNoticesReadAHeldProfile() throws {
        let json = #"{"quarantine": null, "held_lists": [], "profile_hold": {"category": "other"}}"#

        let notices = try JSONDecoder().decode(LoadedModerationNotices.self, from: Data(json.utf8)).notices

        XCTAssertEqual(notices, ModerationNotices(quarantine: nil, heldLists: [:], profileHold: .other))
    }

    func testNoticesReadARemovalAndWhenItEnds() throws {
        let json = #"""
        {"quarantine": {"category": "other"}, "held_lists": [], "profile_hold": null,
         "removal": {"reason": "under_minimum_age", "ends_at": "2026-11-23T10:15:30.123456+00:00"}}
        """#

        let notices = try JSONDecoder().decode(LoadedModerationNotices.self, from: Data(json.utf8)).notices

        XCTAssertEqual(notices.removal?.reason, .underMinimumAge)
        XCTAssertEqual(notices.removal?.endsAt.timeIntervalSince1970 ?? 0, 1_795_428_930.123, accuracy: 0.001)
    }

    func testNoNoticesReadAsNone() throws {
        let json = #"{"quarantine": null, "held_lists": []}"#

        let notices = try JSONDecoder().decode(LoadedModerationNotices.self, from: Data(json.utf8)).notices

        XCTAssertEqual(notices, .none)
    }

    func testSomethingNoLongerThereToReportIsNotFound() {
        for code in ["CT002", "CT005", "CT010"] {
            let error = PostgrestError(code: code, message: "gone")
            XCTAssertEqual(ModerationRepositoryError.classify(error, otherwise: .saveFailed), .notFound, code)
        }
    }

    func testARejectedEmailAddressIsInvalidEmail() {
        let error = PostgrestError(code: "CT014", message: "that is not an email address")

        XCTAssertEqual(ModerationRepositoryError.classify(error, otherwise: .saveFailed), .invalidEmail)
    }

    func testAnythingElseIsTheCallersOwnFailure() {
        struct StubError: Error {}

        XCTAssertEqual(ModerationRepositoryError.classify(StubError(), otherwise: .loadFailed), .loadFailed)
    }
}
