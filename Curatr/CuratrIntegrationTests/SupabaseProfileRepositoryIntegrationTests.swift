import Supabase
import UIKit
import XCTest
@testable import Curatr

/// Profiles end to end against a real local Supabase project (`supabase start`, then `supabase db
/// reset`): `profile.test.sql` and `profile_picture_and_bio.test.sql` prove the rules; these prove
/// the Swift side — an Account editing its own Profile, picture bytes included, and anyone else
/// reading it, and finding it from a List the Account owns.
///
/// Edits the seeded owner's Profile (`@oliveowner`), and puts it back as seed.sql left it after.
final class SupabaseProfileRepositoryIntegrationTests: XCTestCase {
    private var createdListIDs: [UUID] = []

    private let ownerSession = IntegrationTestSupport.accountSession(for: IntegrationTestSupport.ownerAccountID)
    private let otherSession = IntegrationTestSupport.accountSession(for: IntegrationTestSupport.otherAccountID)

    override func tearDown() async throws {
        try await IntegrationTestSupport.serviceRoleClient
            .from("profile")
            .update(SeededProfileRow(displayName: "Olive Owner", bio: nil, picturePhotoID: nil))
            .eq("account_id", value: IntegrationTestSupport.ownerAccountID)
            .execute()
        if !createdListIDs.isEmpty {
            try await IntegrationTestSupport.serviceRoleClient
                .from("watch").delete().in("list_id", values: createdListIDs).execute()
            try await IntegrationTestSupport.serviceRoleClient
                .from("list").delete().in("id", values: createdListIDs).execute()
            createdListIDs = []
        }
    }

    func testAnAccountReadsAndEditsItsOwnProfile() async throws {
        let repository = SupabaseProfileRepository(accountSession: ownerSession)

        let loaded = try await repository.loadOwnProfile()
        XCTAssertEqual(loaded.profile, Profile(handle: "oliveowner", displayName: "Olive Owner", bio: nil, picture: nil))
        XCTAssertEqual(loaded.signedInName, "Olive Owner")
        XCTAssertFalse(loaded.isPublic, "the seeded List is Private")

        var edit = ProfileEdit(profile: loaded.profile)
        edit.displayName = " Olive O. "
        edit.bio = "Coffee, mostly."
        let saved = try await repository.saveOwnProfile(edit)

        XCTAssertEqual(saved.profile, Profile(handle: "oliveowner", displayName: "Olive O.", bio: "Coffee, mostly.", picture: nil))
        let reloaded = try await repository.loadOwnProfile()
        XCTAssertEqual(reloaded, saved)
    }

    func testAnyoneSeesAProfileWithItsPublicListsOnly() async throws {
        let publicList = try await createList(ListDetails(name: "Coffee", description: "Flat whites", visibility: .public))
        _ = try await createList(ListDetails(name: "Secret", visibility: .private))
        var edit = ProfileEdit(profile: try await SupabaseProfileRepository(accountSession: ownerSession).loadOwnProfile().profile)
        edit.bio = "Coffee, mostly."
        _ = try await SupabaseProfileRepository(accountSession: ownerSession).saveOwnProfile(edit)

        let seen = try await SupabaseProfileRepository(accountSession: otherSession).loadProfile(handle: "OliveOwner")

        XCTAssertEqual(seen.profile, Profile(handle: "oliveowner", displayName: "Olive Owner", bio: "Coffee, mostly.", picture: nil))
        let shareLink = try await SupabaseSharingRepository(accountSession: ownerSession).loadShareLink(for: publicList)
        XCTAssertFalse(seen.lists.contains { $0.details.name == "Secret" })
        XCTAssertEqual(seen.lists.first, ProfileList(
            id: publicList,
            shareLink: try XCTUnwrap(shareLink),
            details: ListDetails(name: "Coffee", description: "Flat whites", visibility: .public),
            owner: nil
        ))
    }

    func testAProfileWithNoPublicListIsNotFound() async throws {
        do {
            _ = try await SupabaseProfileRepository(accountSession: otherSession).loadProfile(handle: "oliveowner")
            XCTFail("expected profileNotFound")
        } catch {
            XCTAssertEqual(error as? ProfileRepositoryError, .profileNotFound)
        }
    }

    func testAnAccountPicksItsHandleAndCanTakeItsOldOneBack() async throws {
        let repository = SupabaseProfileRepository(accountSession: ownerSession)

        let renamed = try await repository.setHandle("Olive_Picks")
        XCTAssertEqual(renamed.profile.handle, "olive_picks")
        XCTAssertNil(renamed.renamableFrom, "a private Profile renames freely")

        do {
            _ = try await SupabaseProfileRepository(accountSession: otherSession).setHandle("oliveowner")
            XCTFail("expected handleTaken")
        } catch {
            XCTAssertEqual(error as? ProfileRepositoryError, .handleTaken, "a let-go Handle is held for its Account")
        }
        let restored = try await repository.setHandle("oliveowner")
        XCTAssertEqual(restored.profile.handle, "oliveowner")
    }

    func testAHandleNobodyHoldsIsNotFound() async throws {
        do {
            _ = try await SupabaseProfileRepository(accountSession: otherSession).loadProfile(handle: "nobody_holds_this")
            XCTFail("expected profileNotFound")
        } catch {
            XCTAssertEqual(error as? ProfileRepositoryError, .profileNotFound)
        }
    }

    func testAProfilePictureIsUploadedByItsAccountAndSeenByAnyone() async throws {
        let repository = SupabaseProfileRepository(accountSession: ownerSession)
        var edit = ProfileEdit(profile: try await repository.loadOwnProfile().profile)
        let picture = PhotoID()
        edit.picture = picture
        let jpeg = try testJPEG()

        let saved = try await repository.saveOwnProfile(edit)
        try await SupabasePhotoStore(accountSession: ownerSession).upload(jpeg, for: picture)

        XCTAssertEqual(saved.profile.picture, picture)
        let urls = try await SupabasePhotoStore(accountSession: otherSession).signedURLs(for: [picture])
        let url = try XCTUnwrap(urls[picture])
        let (fetched, response) = try await URLSession.shared.data(from: url)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
        XCTAssertEqual(fetched, jpeg)
    }

    func testAListSomeoneElseSeesNamesItsOwner() async throws {
        let listID = try await createList(ListDetails(name: "Coffee", visibility: .public))
        let shareLink = try await SupabaseSharingRepository(accountSession: ownerSession).loadShareLink(for: listID)
        let link = try XCTUnwrap(shareLink)
        let other = SupabaseSharingRepository(accountSession: otherSession)

        let preview = try await other.open(link)
        _ = try await other.watch(link)
        let watched = try await other.loadWatchedLists()

        let owner = ProfileSummary(handle: "oliveowner", displayName: "Olive Owner")
        XCTAssertEqual(preview.owner, owner)
        guard case let .available(summary) = watched.first(where: { $0.id == listID }) else {
            return XCTFail("the Watched List isn't available")
        }
        XCTAssertEqual(summary.owner, owner)
    }

    private func createList(_ details: ListDetails) async throws -> ListID {
        let listID = try await SupabaseSchemaRepository(accountSession: ownerSession).create(list: details, schema: SchemaDraft())
        createdListIDs.append(listID.rawValue)
        return listID
    }

    private func testJPEG() throws -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: 40, height: 30), format: format).image { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 40, height: 30))
        }
        return try XCTUnwrap(PhotoDownscale.jpeg(from: image))
    }
}

/// The editable columns, as the service-role client puts the seeded Profile back.
private struct SeededProfileRow: Encodable {
    let displayName: String?
    let bio: String?
    let picturePhotoID: UUID?

    enum CodingKeys: String, CodingKey {
        case displayName = "display_name"
        case bio
        case picturePhotoID = "picture_photo_id"
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(displayName, forKey: .displayName)
        try container.encode(bio, forKey: .bio)
        try container.encode(picturePhotoID, forKey: .picturePhotoID)
    }
}
