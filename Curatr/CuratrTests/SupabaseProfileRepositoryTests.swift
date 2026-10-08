import XCTest
@testable import Curatr

/// Covers the pure mapping from `load_profile` and the owner a shared List carries to their
/// models. The rules behind them are `profile.test.sql`'s; the round trip is the integration
/// target's.
final class SupabaseProfileRepositoryTests: XCTestCase {
    func testAProfileReadsItsFieldsAndItsListsWithTheirShareLinksAndOwners() throws {
        let listID = UUID()
        let pictureID = UUID()
        let json = """
        {"handle": "kaisu", "display_name": null, "bio": "Burgers, mostly.", "picture_photo_id": "\(pictureID)",
         "lists": [{"list_id": "\(listID)", "share_token": "tok",
                    "details": {"name": "Coffee", "description": "", "icon": null, "visibility": "public"},
                    "owner": {"handle": "mia", "display_name": "Mia Meta"}}]}
        """

        let profile = try JSONDecoder().decode(LoadedProfile.self, from: Data(json.utf8)).publicProfile

        XCTAssertEqual(profile, PublicProfile(
            profile: Profile(handle: "kaisu", displayName: nil, bio: "Burgers, mostly.", picture: PhotoID(rawValue: pictureID)),
            lists: [ProfileList(
                id: ListID(rawValue: listID),
                shareLink: .shareLink(token: "tok"),
                details: ListDetails(name: "Coffee", visibility: .public),
                owner: ProfileSummary(handle: "mia", displayName: "Mia Meta")
            )]
        ))
    }

    func testAWatchedListNamesItsOwner() throws {
        let listID = UUID()
        let json = """
        [{"list_id": "\(listID)", "list_name": "Coffee",
          "details": {"name": "Coffee", "description": "", "icon": null, "visibility": "public"},
          "permission": "view", "owner": {"handle": "kaisu", "display_name": "Kai Su"}}]
        """

        let watched = try JSONDecoder().decode([LoadedWatchedList].self, from: Data(json.utf8)).map(\.watchedList)

        guard case let .available(summary) = watched.first else { return XCTFail("expected an available List") }
        XCTAssertEqual(summary.owner, ProfileSummary(handle: "kaisu", displayName: "Kai Su"))
    }

    func testAPreviewNamesItsOwner() throws {
        let json = """
        {"list_id": "\(UUID())", "permission": "view",
         "details": {"name": "Coffee", "description": "", "icon": null, "visibility": "public"},
         "schema": {"rating_enabled": true, "rating_required": false, "fields": []},
         "entries": [], "owner": {"handle": "kaisu", "display_name": null}}
        """

        let preview = try JSONDecoder().decode(LoadedSharedListPreview.self, from: Data(json.utf8)).preview

        XCTAssertEqual(preview.owner, ProfileSummary(handle: "kaisu", displayName: nil))
    }
}
