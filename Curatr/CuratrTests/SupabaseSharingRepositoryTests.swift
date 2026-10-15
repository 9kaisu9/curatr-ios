import Supabase
import XCTest
@testable import Curatr

/// Covers the pure mapping from Sharing's RPC results to their models. The RPCs themselves —
/// owner-only enforcement, single-use and expiring links, the dead tile — are covered at the SQL
/// level by `supabase/tests/database/sharing.test.sql`, and end to end by the integration target.
final class SupabaseSharingRepositoryTests: XCTestCase {
    private let listID = UUID()
    private let accountID = UUID()

    func testAPreviewReadsTheListsDetailsSchemaEntriesAndPermission() throws {
        let json = """
        {
          "list_id": "\(listID)",
          "permission": "edit",
          "details": {"name": "Coffee", "description": "Flat whites", "icon": null, "visibility": "private"},
          "schema": {"rating_enabled": true, "rating_required": false, "fields": []},
          "entries": [{"id": "\(UUID())", "name": "Prufrock", "rating": 8.5, "values": [], "photos": []}]
        }
        """

        let preview = try JSONDecoder().decode(LoadedSharedListPreview.self, from: Data(json.utf8)).preview

        XCTAssertEqual(preview.listID, ListID(rawValue: listID))
        XCTAssertEqual(preview.permission, .edit)
        XCTAssertEqual(preview.details, ListDetails(name: "Coffee", description: "Flat whites", visibility: .private))
        XCTAssertTrue(preview.schema.ratingEnabled)
        XCTAssertEqual(preview.entries.map(\.name), ["Prufrock"])
    }

    func testAWatchedListStillReachableCarriesItsDetailsAndPermission() throws {
        let json = """
        [{"list_id": "\(listID)", "list_name": "Coffee",
          "details": {"name": "Coffee", "description": "", "icon": null, "visibility": "public"},
          "permission": "view"}]
        """

        let watched = try JSONDecoder().decode([LoadedWatchedList].self, from: Data(json.utf8)).map(\.watchedList)

        XCTAssertEqual(watched, [.available(ListSummary(
            id: ListID(rawValue: listID),
            details: ListDetails(name: "Coffee", visibility: .public),
            access: .watching(.view, invited: false)
        ))])
    }

    func testAWatchedListReachedThroughAGrantSaysSo() throws {
        let json = """
        [{"list_id": "\(listID)", "list_name": "Coffee",
          "details": {"name": "Coffee", "description": "", "icon": null, "visibility": "private"},
          "permission": "edit", "invited": true}]
        """

        let watched = try JSONDecoder().decode([LoadedWatchedList].self, from: Data(json.utf8)).map(\.watchedList)

        XCTAssertEqual(watched, [.available(ListSummary(
            id: ListID(rawValue: listID),
            details: ListDetails(name: "Coffee"),
            access: .watching(.edit, invited: true)
        ))])
    }

    func testAWatchedListNoLongerReachableIsADeadTileUnderItsLastName() throws {
        let json = """
        [{"list_id": "\(listID)", "list_name": "Coffee", "details": null, "permission": null}]
        """

        let watched = try JSONDecoder().decode([LoadedWatchedList].self, from: Data(json.utf8)).map(\.watchedList)

        XCTAssertEqual(watched, [.unavailable(listID: ListID(rawValue: listID), name: "Coffee")])
    }

    func testAMembershipReadsGrantsApartFromWatchers() throws {
        let watcherID = UUID()
        let json = """
        {"grants": [{"account_id": "\(accountID)", "name": "Vera", "permission": "edit"}],
         "watchers": [{"account_id": "\(watcherID)", "name": "wes@example.com"}]}
        """

        let membership = try JSONDecoder().decode(LoadedMembership.self, from: Data(json.utf8)).membership

        XCTAssertEqual(membership, Membership(
            grants: [.init(accountID: AccountID(rawValue: accountID), name: "Vera", permission: .edit)],
            watchers: [.init(accountID: AccountID(rawValue: watcherID), name: "wes@example.com")]
        ))
    }

    func testAnUnknownPermissionFailsTheDecodeRatherThanGuessing() {
        let json = """
        {"grants": [{"account_id": "\(accountID)", "name": "Vera", "permission": "admin"}], "watchers": []}
        """

        XCTAssertThrowsError(try JSONDecoder().decode(LoadedMembership.self, from: Data(json.utf8)))
    }

    func testANoSuchLinkRejectionIsLinkNotFound() {
        let error = PostgrestError(code: "CT010", message: "no such link")

        XCTAssertEqual(SharingRepositoryError.classify(error, otherwise: .loadFailed), .linkNotFound)
    }

    func testANotYourListRejectionIsListNotFound() {
        let error = PostgrestError(code: "CT002", message: "no List")

        XCTAssertEqual(SharingRepositoryError.classify(error, otherwise: .saveFailed), .listNotFound)
    }

    func testAnyOtherFailureIsWhicheverTheCallerWasIn() {
        XCTAssertEqual(SharingRepositoryError.classify(URLError(.notConnectedToInternet), otherwise: .saveFailed), .saveFailed)
    }

    func testAQuarantinedAccountsRejectionSaysSo() {
        let error = PostgrestError(code: "CT012", message: "this Account is in Quarantine")

        XCTAssertEqual(SharingRepositoryError.classify(error, otherwise: .saveFailed), .accountQuarantined)
    }

    func testARejectionDuringAccountDeletionSaysSo() {
        let error = PostgrestError(code: "CT016", message: "this Account is being deleted")

        XCTAssertEqual(SharingRepositoryError.classify(error, otherwise: .saveFailed), .accountBeingDeleted)
    }
}
