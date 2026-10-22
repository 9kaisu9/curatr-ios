import Supabase
import XCTest
@testable import Curatr

/// Photo end to end against a real local Supabase project (`supabase start`, then `supabase db
/// reset`): `SupabaseEntryRepository` writing the `photo` rows, `SupabasePhotoStore` uploading and
/// signing the bytes, Storage's policies deciding who may do either, and the purge trigger deleting
/// the bytes when a Photo leaves (ADR-0006). The purge goes through pg_net after commit, so the
/// tests that check bytes are gone poll for a few seconds rather than asserting at once.
final class SupabasePhotoStoreIntegrationTests: XCTestCase {
    private static let menuPhotosFieldID = UUID(uuidString: "a0000000-0000-0000-0000-000000000007")!

    private var insertedEntryIDs: [UUID] = []
    private var insertedListIDs: [UUID] = []

    override func tearDown() async throws {
        if !insertedEntryIDs.isEmpty {
            try await IntegrationTestSupport.serviceRoleClient
                .from("entry").delete().in("id", values: insertedEntryIDs).execute()
            insertedEntryIDs = []
        }
        if !insertedListIDs.isEmpty {
            try await IntegrationTestSupport.serviceRoleClient
                .from("list").delete().in("id", values: insertedListIDs).execute()
            insertedListIDs = []
        }
    }

    func testAnUploadedPhotoIsFetchedThroughASignedURL() async throws {
        let (entry, mainPhoto, _) = try await savedEntryWithPhotos(in: SeededEntryFixtures.listID)
        let jpeg = try testJPEG()

        try await ownerStore.upload(jpeg, for: mainPhoto)
        let urls = try await ownerStore.signedURLs(for: [mainPhoto])

        let url = try XCTUnwrap(urls[mainPhoto])
        let (fetched, response) = try await URLSession.shared.data(from: url)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
        XCTAssertEqual(fetched, jpeg)
        _ = entry
    }

    func testRetryingAnUploadReplacesWhatAnEarlierAttemptLeft() async throws {
        let (_, mainPhoto, _) = try await savedEntryWithPhotos(in: SeededEntryFixtures.listID)
        let jpeg = try testJPEG()

        try await ownerStore.upload(Data(jpeg.prefix(64)), for: mainPhoto)
        try await ownerStore.upload(jpeg, for: mainPhoto)

        let stored = try await IntegrationTestSupport.serviceRoleClient.storage.from("photo")
            .download(path: mainPhoto.objectName)
        XCTAssertEqual(stored, jpeg)
    }

    func testLoadingTheEntryReturnsItsMainPhotoAndFieldPhotos() async throws {
        let (entry, mainPhoto, menuPhotos) = try await savedEntryWithPhotos(in: SeededEntryFixtures.listID)

        let loaded = try await ownerRepository.load(listID: SeededEntryFixtures.listID)

        let stored = try XCTUnwrap(loaded.first { $0.id.rawValue == entry.id })
        XCTAssertEqual(stored.mainPhoto, mainPhoto)
        XCTAssertEqual(stored.fieldValues[Self.menuPhotosFieldID], .photo(menuPhotos))
    }

    /// Refused outright, not failed: `PhotoUploads` lets such a Photo go rather than retry it (#104).
    func testBytesForAPhotoNoEntryHoldsAreRefused() async throws {
        do {
            try await ownerStore.upload(try testJPEG(), for: PhotoID())
            XCTFail("an upload for a Photo no row claims succeeded")
        } catch {
            XCTAssertEqual(error as? PhotoStoreError, .refused, "\(error)")
        }
    }

    func testBytesForAPhotoWhoseEntryWasDeletedAreRefused() async throws {
        let (entry, mainPhoto, _) = try await savedEntryWithPhotos(in: SeededEntryFixtures.listID)
        try await ownerRepository.delete(entryID: EntryID(rawValue: entry.id))

        do {
            try await ownerStore.upload(try testJPEG(), for: mainPhoto)
            XCTFail("an upload for a deleted Entry's Photo succeeded")
        } catch {
            XCTAssertEqual(error as? PhotoStoreError, .refused, "\(error)")
        }
    }

    func testAnOriginalSizedImageIsRefused() async throws {
        let (_, mainPhoto, _) = try await savedEntryWithPhotos(in: SeededEntryFixtures.listID)
        let oversized = Data([0xFF, 0xD8, 0xFF, 0xE0]) + Data(count: 3 * 1024 * 1024)

        do {
            try await ownerStore.upload(oversized, for: mainPhoto)
            XCTFail("a 3 MB upload was accepted")
        } catch {
            XCTAssertNotEqual(error as? PhotoStoreError, .refused, "too large is a failure, not a refusal")
        }
    }

    func testAnotherAccountCanNeitherSeeNorUploadThePhoto() async throws {
        let (_, mainPhoto, _) = try await savedEntryWithPhotos(in: SeededEntryFixtures.listID)
        try await ownerStore.upload(try testJPEG(), for: mainPhoto)
        let otherStore = SupabasePhotoStore(
            accountSession: IntegrationTestSupport.accountSession(for: IntegrationTestSupport.otherAccountID)
        )

        let urls = try await otherStore.signedURLs(for: [mainPhoto])
        XCTAssertEqual(urls, [:])
        do {
            try await otherStore.upload(try testJPEG(), for: mainPhoto)
            XCTFail("another Account overwrote the owner's Photo")
        } catch {}
    }

    /// A Photo's thumbnail is its Photo's in every respect: its owner stores and signs it, and
    /// nobody who couldn't see the Photo can see or write it.
    func testAPhotosThumbnailIsStoredAndSignedBesideItForItsOwnerOnly() async throws {
        let (_, mainPhoto, _) = try await savedEntryWithPhotos(in: SeededEntryFixtures.listID)
        // Larger than a thumbnail, so the thumbnail really is a different, smaller copy.
        let photo = try testJPEG(width: 800, height: 600)
        let thumbnail = try XCTUnwrap(PhotoDownscale.thumbnailJPEG(from: photo))
        XCTAssertNotEqual(thumbnail, photo, "the check below must tell the two copies apart")
        try await ownerStore.upload(photo, for: mainPhoto)

        try await ownerStore.upload(thumbnail, for: mainPhoto, as: .thumbnail)

        let urls = try await ownerStore.signedURLs(for: [mainPhoto], as: .thumbnail)
        let url = try XCTUnwrap(urls[mainPhoto])
        let (fetched, _) = try await URLSession.shared.data(from: url)
        XCTAssertEqual(fetched, thumbnail)
        let otherStore = SupabasePhotoStore(
            accountSession: IntegrationTestSupport.accountSession(for: IntegrationTestSupport.otherAccountID)
        )
        let othersURLs = try await otherStore.signedURLs(for: [mainPhoto], as: .thumbnail)
        XCTAssertEqual(othersURLs, [:])
        do {
            try await otherStore.upload(thumbnail, for: mainPhoto, as: .thumbnail)
            XCTFail("another Account overwrote the owner's thumbnail")
        } catch {}
    }

    /// A Photo stored before thumbnails has none: signing one gives it no URL, rather than failing
    /// the request, so a tile falls back to the full bytes.
    func testAPhotoWithNoThumbnailHasNoThumbnailURL() async throws {
        let (_, mainPhoto, _) = try await savedEntryWithPhotos(in: SeededEntryFixtures.listID)
        try await ownerStore.upload(try testJPEG(), for: mainPhoto)

        let urls = try await ownerStore.signedURLs(for: [mainPhoto], as: .thumbnail)

        XCTAssertEqual(urls, [:])
    }

    /// A Photo whose Entry saved but whose bytes never arrived: neither copy signs, and the request
    /// still succeeds — which is how its editor's tile knows to say it didn't upload (#149).
    func testAPhotoWhoseBytesNeverArrivedSignsNeitherCopy() async throws {
        let (_, mainPhoto, _) = try await savedEntryWithPhotos(in: SeededEntryFixtures.listID)

        let thumbnails = try await ownerStore.signedURLs(for: [mainPhoto], as: .thumbnail)
        let full = try await ownerStore.signedURLs(for: [mainPhoto], as: .full)

        XCTAssertEqual(thumbnails, [:])
        XCTAssertEqual(full, [:])
    }

    func testRemovingAPhotoDeletesItsThumbnailWithIt() async throws {
        let (entry, _, menuPhotos) = try await savedEntryWithPhotos(in: SeededEntryFixtures.listID)
        let photo = try testJPEG()
        try await ownerStore.upload(photo, for: menuPhotos[0])
        try await ownerStore.upload(try XCTUnwrap(PhotoDownscale.thumbnailJPEG(from: photo)), for: menuPhotos[0], as: .thumbnail)

        var edit = entry
        edit.setFieldValue(FieldValue.photos(menuPhotos, removing: menuPhotos[0]), for: Self.menuPhotosFieldID)
        try await ownerRepository.update(entry: edit)

        try await assertBytesEventuallyGone(menuPhotos[0])
        try await assertBytesEventuallyGone(menuPhotos[0], as: .thumbnail)
    }

    func testRemovingAPhotoDeletesItsBytes() async throws {
        let (entry, mainPhoto, menuPhotos) = try await savedEntryWithPhotos(in: SeededEntryFixtures.listID)
        try await ownerStore.upload(try testJPEG(), for: menuPhotos[0])
        try await ownerStore.upload(try testJPEG(), for: menuPhotos[1])

        var edit = entry
        edit.setFieldValue(FieldValue.photos(menuPhotos, removing: menuPhotos[0]), for: Self.menuPhotosFieldID)
        try await ownerRepository.update(entry: edit)

        try await assertBytesEventuallyGone(menuPhotos[0])
        let urls = try await ownerStore.signedURLs(for: [menuPhotos[0], menuPhotos[1]])
        XCTAssertEqual(Array(urls.keys), [menuPhotos[1]], "the removed Photo can't be signed; the kept one can")
        _ = mainPhoto
    }

    func testDeletingAnEntryDeletesEveryPhotosBytes() async throws {
        let (entry, mainPhoto, menuPhotos) = try await savedEntryWithPhotos(in: SeededEntryFixtures.listID)
        for photo in [mainPhoto] + menuPhotos {
            try await ownerStore.upload(try testJPEG(), for: photo)
        }

        try await ownerRepository.delete(entryID: EntryID(rawValue: entry.id))

        for photo in [mainPhoto] + menuPhotos {
            try await assertBytesEventuallyGone(photo)
        }
    }

    func testLosingTheListLosesItsPhotosAtOnce() async throws {
        let listID = try await insertedList()
        let (_, mainPhoto, _) = try await savedEntryWithPhotos(in: ListID(rawValue: listID))
        try await ownerStore.upload(try testJPEG(), for: mainPhoto)

        try await IntegrationTestSupport.serviceRoleClient.from("list").delete().eq("id", value: listID).execute()

        let urls = try await ownerStore.signedURLs(for: [mainPhoto])
        XCTAssertEqual(urls, [:], "no new URL the moment the List is gone")
        try await assertBytesEventuallyGone(mainPhoto)
    }

    func testTheShareLinkSignerSignsAListsPhotosOnlyForItsCurrentShareLink() async throws {
        let listID = try await insertedList()
        let (_, mainPhoto, _) = try await savedEntryWithPhotos(in: ListID(rawValue: listID))
        try await ownerStore.upload(try testJPEG(), for: mainPhoto)

        try await IntegrationTestSupport.serviceRoleClient
            .from("list").update(["visibility": "public"]).eq("id", value: listID).execute()
        let token = try await shareLinkToken(for: listID)
        let withToken = try await signPhotoURLsAnonymously([mainPhoto], token: token)
        XCTAssertEqual(Array(withToken.keys), [mainPhoto.objectName])
        let withoutToken = try await signPhotoURLsAnonymously([mainPhoto])
        XCTAssertEqual(withoutToken, [:], "a Public List's Photo is never signed without its Share Link (#111)")

        try await IntegrationTestSupport.serviceRoleClient
            .from("list").update(["visibility": "private"]).eq("id", value: listID).execute()
        let afterPrivate = try await signPhotoURLsAnonymously([mainPhoto], token: token)
        XCTAssertEqual(afterPrivate, [:])
    }

    /// A Private List's grant-link preview, signed out: the link alone signs its Photos, thumbnails
    /// and icon, served from a URL the device can reach (#107).
    func testAGrantLinksPreviewSignsTheListsPhotosByTheLinkAloneSignedOut() async throws {
        let icon = PhotoID()
        let listID = try await insertedList(icon: .photo(icon))
        let (_, mainPhoto, _) = try await savedEntryWithPhotos(in: ListID(rawValue: listID))
        let photo = try testJPEG(width: 800, height: 600)
        let thumbnail = try XCTUnwrap(PhotoDownscale.thumbnailJPEG(from: photo))
        try await ownerStore.upload(photo, for: mainPhoto)
        try await ownerStore.upload(thumbnail, for: mainPhoto, as: .thumbnail)
        try await ownerStore.upload(try testJPEG(), for: icon)
        let link = try await SupabaseSharingRepository(
            accountSession: IntegrationTestSupport.accountSession(for: IntegrationTestSupport.ownerAccountID)
        ).createGrantLink(for: ListID(rawValue: listID), permission: .view)
        let previewStore = LinkPhotoStore(link: link, accountSession: nil)

        let thumbnailURLs = try await previewStore.signedURLs(for: [mainPhoto, PhotoID()], as: .thumbnail)
        let (fetched, _) = try await URLSession.shared.data(from: try XCTUnwrap(thumbnailURLs[mainPhoto]))
        XCTAssertEqual(fetched, thumbnail)
        XCTAssertEqual(Array(thumbnailURLs.keys), [mainPhoto], "an id from no List of the link's is refused")
        let fullURLs = try await previewStore.signedURLs(for: [mainPhoto, icon])
        XCTAssertEqual(Set(fullURLs.keys), [mainPhoto, icon])

        let stale = LinkPhotoStore(link: .grant(token: String(repeating: "x", count: 32)), accountSession: nil)
        let staleURLs = try await stale.signedURLs(for: [mainPhoto])
        XCTAssertEqual(staleURLs, [:])
    }

    // MARK: List icon photos (#105)

    func testAListIconPhotoIsStoredByReferenceAndSignedOnlyForItsOwner() async throws {
        let icon = PhotoID()
        let listID = try await insertedList(icon: .photo(icon))
        let jpeg = try testJPEG()

        try await ownerStore.upload(jpeg, for: icon)

        let loaded = try await ownerSchemaRepository.loadListDetails(listID: ListID(rawValue: listID))
        XCTAssertEqual(loaded.icon, .photo(icon))
        let ownerURLs = try await ownerStore.signedURLs(for: [icon])
        let url = try XCTUnwrap(ownerURLs[icon])
        let (fetched, _) = try await URLSession.shared.data(from: url)
        XCTAssertEqual(fetched, jpeg)
        let otherStore = SupabasePhotoStore(
            accountSession: IntegrationTestSupport.accountSession(for: IntegrationTestSupport.otherAccountID)
        )
        let otherURLs = try await otherStore.signedURLs(for: [icon])
        XCTAssertEqual(otherURLs, [:])
    }

    func testReplacingThenRemovingAListIconPhotoDeletesEachOnesBytes() async throws {
        let first = PhotoID()
        let second = PhotoID()
        let listID = ListID(rawValue: try await insertedList(icon: .photo(first)))
        try await ownerStore.upload(try testJPEG(), for: first)

        try await ownerSchemaRepository.saveListDetails(ListDetails(name: "Losable", icon: .photo(second)), for: listID)
        try await ownerStore.upload(try testJPEG(), for: second)
        try await assertBytesEventuallyGone(first)

        try await ownerSchemaRepository.saveListDetails(ListDetails(name: "Losable", icon: nil), for: listID)
        try await assertBytesEventuallyGone(second)
    }

    func testDeletingAListDeletesItsIconPhoto() async throws {
        let icon = PhotoID()
        let listID = try await insertedList(icon: .photo(icon))
        try await ownerStore.upload(try testJPEG(), for: icon)

        try await IntegrationTestSupport.serviceRoleClient.from("list").delete().eq("id", value: listID).execute()

        try await assertBytesEventuallyGone(icon)
    }

    func testTheShareLinkSignerSignsAPublicListsIcon() async throws {
        let icon = PhotoID()
        let listID = try await insertedList(icon: .photo(icon))
        try await ownerStore.upload(try testJPEG(), for: icon)

        let whilePrivate = try await signPhotoURLsAnonymously([icon])
        XCTAssertEqual(whilePrivate, [:])

        try await IntegrationTestSupport.serviceRoleClient
            .from("list").update(["visibility": "public"]).eq("id", value: listID).execute()
        let whilePublic = try await signPhotoURLsAnonymously([icon])
        XCTAssertEqual(Array(whilePublic.keys), [icon.objectName])
    }

    // MARK: Helpers

    private var ownerSchemaRepository: SupabaseSchemaRepository {
        SupabaseSchemaRepository(
            accountSession: IntegrationTestSupport.accountSession(for: IntegrationTestSupport.ownerAccountID)
        )
    }

    private var ownerRepository: SupabaseEntryRepository {
        SupabaseEntryRepository(
            accountSession: IntegrationTestSupport.accountSession(for: IntegrationTestSupport.ownerAccountID)
        )
    }

    private var ownerStore: SupabasePhotoStore {
        SupabasePhotoStore(
            accountSession: IntegrationTestSupport.accountSession(for: IntegrationTestSupport.ownerAccountID)
        )
    }

    /// Saves an Entry with a Main Photo and two Menu Photos — the rows only; no bytes uploaded.
    private func savedEntryWithPhotos(in listID: ListID) async throws -> (EntryDraft, PhotoID, [PhotoID]) {
        var entry = EntryDraft(schema: SeededEntryFixtures.schema)
        entry.setName("Photographed")
        let mainPhoto = PhotoID()
        let menuPhotos = [PhotoID(), PhotoID()]
        entry.setMainPhoto(mainPhoto)
        entry.setFieldValue(.photo(menuPhotos), for: Self.menuPhotosFieldID)
        insertedEntryIDs.append(entry.id)
        _ = try await ownerRepository.save(entry: entry, to: listID)
        return (entry, mainPhoto, menuPhotos)
    }

    /// A fresh List owned by the seeded owner, so a test can lose it or make it Public without
    /// touching the List every other test shares. Only its Entries' Main Photos are used: the
    /// seeded Menu Photos Field belongs to the shared List, so `save_entry` drops Photos for it here.
    private func insertedList(icon: ListIcon? = nil) async throws -> UUID {
        let listID = try await ownerSchemaRepository.create(list: ListDetails(name: "Losable", icon: icon), schema: SchemaDraft())
        insertedListIDs.append(listID.rawValue)
        return listID.rawValue
    }

    /// Signs as the Share Link page does with `token`, or as the web Profile does without one.
    private func signPhotoURLsAnonymously(_ photoIDs: [PhotoID], token: String? = nil) async throws -> [String: String] {
        var request = URLRequest(url: SupabaseConfig.url.appendingPathComponent("functions/v1/sign-photo-urls"))
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(SignRequest(photoIDs: photoIDs.map(\.objectName), token: token))
        let (data, response) = try await URLSession.shared.data(for: request)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
        return try JSONDecoder().decode([String: [String: String]].self, from: data)["urls"] ?? [:]
    }

    private struct SignRequest: Encodable {
        let photoIDs: [String]
        let token: String?

        enum CodingKeys: String, CodingKey {
            case photoIDs = "photo_ids"
            case token
        }
    }

    private struct ShareLinkTokenRow: Decodable {
        let token: String
    }

    private func shareLinkToken(for listID: UUID) async throws -> String {
        let rows: [ShareLinkTokenRow] = try await IntegrationTestSupport.serviceRoleClient
            .from("share_link").select("token").eq("list_id", value: listID).execute().value
        return try XCTUnwrap(rows.first?.token)
    }

    private func assertBytesEventuallyGone(
        _ photoID: PhotoID,
        as rendition: PhotoRendition = .full,
        file: StaticString = #filePath,
        line: UInt = #line
    ) async throws {
        let name = rendition.objectName(for: photoID)
        let deadline = Date().addingTimeInterval(10)
        while Date() < deadline {
            let remaining = try await IntegrationTestSupport.serviceRoleClient.storage.from("photo")
                .list(options: SearchOptions(search: name))
            if !remaining.contains(where: { $0.name == name }) {
                return
            }
            try await Task.sleep(for: .milliseconds(250))
        }
        XCTFail("\(name) is still in Storage", file: file, line: line)
    }

    private func testJPEG(width: Int = 40, height: Int = 30) throws -> Data {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { context in
            UIColor.systemPink.setFill()
            context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        }
        return try XCTUnwrap(PhotoDownscale.jpeg(from: image))
    }
}
