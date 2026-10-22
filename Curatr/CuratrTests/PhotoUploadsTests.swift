import UIKit
import XCTest
@testable import Curatr

/// `PhotoUploads` against `FakePhotoStore`: a Photo's bytes wait on-device until its Entry is
/// saved, then upload one by one, and a failure costs only that Photo a retry (CONTEXT.md, Photo) —
/// across the app quitting too, against a real directory standing in for Application Support.
@MainActor
final class PhotoUploadsTests: XCTestCase {
    private let jpeg = Data([0xFF, 0xD8, 0xFF, 0xE0])
    private let author = AccountID(rawValue: UUID())
    private let otherAccount = AccountID(rawValue: UUID())
    private var stagedPhotosRoot: URL!

    override func setUp() {
        stagedPhotosRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: stagedPhotosRoot)
    }

    func testAStagedPhotoIsShownFromTheDeviceAndNotUploadedUntilItsEntryIsSaved() async {
        let store = FakePhotoStore()
        let uploads = PhotoUploads(store: store)

        let photoID = uploads.stage(jpeg)

        XCTAssertEqual(uploads.state(of: photoID), .staged)
        XCTAssertEqual(uploads.localJPEG(for: photoID), jpeg)
        let uploaded = await store.uploadedJPEGs
        XCTAssertEqual(uploaded, [:])
    }

    func testUploadingSendsEveryStagedPhoto() async {
        let store = FakePhotoStore()
        let uploads = PhotoUploads(store: store)
        let first = uploads.stage(jpeg)
        let second = uploads.stage(Data([0xFF, 0xD8, 0x00]))

        await uploads.upload([first, second])

        XCTAssertEqual(uploads.state(of: first), .uploaded)
        XCTAssertEqual(uploads.state(of: second), .uploaded)
        let uploaded = await store.uploadedJPEGs
        XCTAssertEqual(uploaded, [first: jpeg, second: Data([0xFF, 0xD8, 0x00])])
    }

    func testAFailedUploadFailsOnlyThatPhotoAndARetrySendsIt() async {
        let store = FakePhotoStore()
        let uploads = PhotoUploads(store: store)
        let flaky = uploads.stage(jpeg)
        let fine = uploads.stage(jpeg)
        await store.failUploads(of: [flaky])

        await uploads.upload([flaky, fine])

        XCTAssertEqual(uploads.state(of: flaky), .failed)
        XCTAssertEqual(uploads.state(of: fine), .uploaded)
        XCTAssertEqual(uploads.localJPEG(for: flaky), jpeg, "a failed Photo keeps its bytes for the retry")

        await store.failUploads(of: [])
        await uploads.retry(flaky)

        XCTAssertEqual(uploads.state(of: flaky), .uploaded)
        let uploaded = await store.uploadedJPEGs
        XCTAssertEqual(uploaded[flaky], jpeg)
    }

    /// Each Photo's thumbnail follows it up, for the tiles that show it everywhere else.
    func testASavedPhotosThumbnailIsUploadedAfterIt() async throws {
        let store = FakePhotoStore()
        let uploads = PhotoUploads(store: store)
        let photo = try realJPEG()
        let photoID = uploads.stage(photo)

        await uploads.upload([photoID])

        XCTAssertEqual(uploads.state(of: photoID), .uploaded)
        let uploaded = await store.uploadedJPEGs
        XCTAssertEqual(uploaded[photoID], photo)
        let thumbnails = await store.uploadedThumbnails
        let thumbnail = try XCTUnwrap(thumbnails[photoID])
        XCTAssertLessThan(thumbnail.count, photo.count)
    }

    /// A thumbnail is only ever a faster way to show a Photo, never the Photo: one that doesn't
    /// arrive leaves its Photo uploaded, shown from its full bytes instead.
    func testAThumbnailThatFailsToUploadLeavesItsPhotoUploaded() async throws {
        let store = FakePhotoStore()
        let uploads = PhotoUploads(store: store)
        let photoID = uploads.stage(try realJPEG())
        await store.failThumbnailUploads(of: [photoID])

        await uploads.upload([photoID])

        XCTAssertEqual(uploads.state(of: photoID), .uploaded)
        let thumbnails = await store.uploadedThumbnails
        XCTAssertNil(thumbnails[photoID])
    }

    func testUploadingIgnoresPhotosThisDeviceNeverStaged() async {
        let store = FakePhotoStore()
        let uploads = PhotoUploads(store: store)
        let alreadyStored = PhotoID()

        await uploads.upload([alreadyStored])

        XCTAssertNil(uploads.state(of: alreadyStored))
        let uploaded = await store.uploadedJPEGs
        XCTAssertEqual(uploaded, [:])
    }

    func testDiscardingForgetsAStagedPhotoThatWasNeverSaved() async {
        let store = FakePhotoStore()
        let uploads = PhotoUploads(store: store)
        let photoID = uploads.stage(jpeg)

        uploads.discard([photoID])
        await uploads.upload([photoID])

        XCTAssertNil(uploads.state(of: photoID))
        XCTAssertNil(uploads.localJPEG(for: photoID))
        let uploaded = await store.uploadedJPEGs
        XCTAssertEqual(uploaded, [:])
    }

    func testDiscardingLeavesASavedPhotoAlone() async {
        let uploads = PhotoUploads(store: FakePhotoStore())
        let photoID = uploads.stage(jpeg)
        await uploads.upload([photoID])

        uploads.discard([photoID])

        XCTAssertEqual(uploads.state(of: photoID), .uploaded)
    }

    func testTheFakeStoreSignsOnlyPhotosItHolds() async throws {
        let store = FakePhotoStore()
        let uploads = PhotoUploads(store: store)
        let stored = uploads.stage(jpeg)
        await uploads.upload([stored])

        let urls = try await store.signedURLs(for: [stored, PhotoID()])

        XCTAssertEqual(Array(urls.keys), [stored])
        XCTAssertEqual(try Data(contentsOf: try XCTUnwrap(urls[stored])), jpeg)
    }

    // MARK: Across the app quitting (#104)

    func testAPhotoStagedWhenTheAppQuitIsUploadedOnTheNextLaunch() async {
        let staged = PhotoUploads(store: FakePhotoStore(), stagedFiles: stagedFiles(for: author)).stage(jpeg)

        let store = FakePhotoStore()
        let relaunched = PhotoUploads(store: store, stagedFiles: stagedFiles(for: author))
        await relaunched.resume()

        XCTAssertEqual(relaunched.state(of: staged), .uploaded)
        XCTAssertEqual(relaunched.localJPEG(for: staged), jpeg)
        let uploaded = await store.uploadedJPEGs
        XCTAssertEqual(uploaded, [staged: jpeg])
    }

    func testAFailedUploadIsRetriedOnTheNextLaunch() async {
        let firstStore = FakePhotoStore()
        let uploads = PhotoUploads(store: firstStore, stagedFiles: stagedFiles(for: author))
        let photoID = uploads.stage(jpeg)
        await firstStore.failUploads(of: [photoID])
        await uploads.upload([photoID])

        let store = FakePhotoStore()
        let relaunched = PhotoUploads(store: store, stagedFiles: stagedFiles(for: author))
        await relaunched.resume()

        XCTAssertEqual(relaunched.state(of: photoID), .uploaded)
        let uploaded = await store.uploadedJPEGs
        XCTAssertEqual(uploaded, [photoID: jpeg])
    }

    func testAResumedUploadThatFailsAgainOffersRetry() async {
        let photoID = PhotoUploads(store: FakePhotoStore(), stagedFiles: stagedFiles(for: author)).stage(jpeg)

        let store = FakePhotoStore()
        await store.failUploads(of: [photoID])
        let relaunched = PhotoUploads(store: store, stagedFiles: stagedFiles(for: author))
        await relaunched.resume()

        XCTAssertEqual(relaunched.state(of: photoID), .failed)
        await store.failUploads(of: [])
        await relaunched.retry(photoID)
        XCTAssertEqual(relaunched.state(of: photoID), .uploaded)
    }

    func testAConfirmedUploadIsNotSentAgainOnTheNextLaunch() async {
        let uploads = PhotoUploads(store: FakePhotoStore(), stagedFiles: stagedFiles(for: author))
        let photoID = uploads.stage(jpeg)
        await uploads.upload([photoID])

        let store = FakePhotoStore()
        let relaunched = PhotoUploads(store: store, stagedFiles: stagedFiles(for: author))
        await relaunched.resume()

        XCTAssertNil(relaunched.state(of: photoID))
        let uploaded = await store.uploadedJPEGs
        XCTAssertEqual(uploaded, [:])
    }

    func testADiscardedPhotoIsNotUploadedOnTheNextLaunch() async {
        let uploads = PhotoUploads(store: FakePhotoStore(), stagedFiles: stagedFiles(for: author))
        let photoID = uploads.stage(jpeg)
        uploads.discard([photoID])

        let store = FakePhotoStore()
        await PhotoUploads(store: store, stagedFiles: stagedFiles(for: author)).resume()

        let uploaded = await store.uploadedJPEGs
        XCTAssertEqual(uploaded, [:])
    }

    /// The Entry never saved — or the Photo or its Entry has since been deleted — so no row claims
    /// the bytes and the backend will never take them: the Photo is let go, not retried forever.
    func testAPhotoTheBackendRefusesIsDiscardedRatherThanRetried() async {
        let photoID = PhotoUploads(store: FakePhotoStore(), stagedFiles: stagedFiles(for: author)).stage(jpeg)

        let refusingStore = FakePhotoStore()
        await refusingStore.refuseUploads(of: [photoID])
        let relaunched = PhotoUploads(store: refusingStore, stagedFiles: stagedFiles(for: author))
        await relaunched.resume()

        XCTAssertNil(relaunched.state(of: photoID))
        XCTAssertNil(relaunched.localJPEG(for: photoID))
        let store = FakePhotoStore()
        await PhotoUploads(store: store, stagedFiles: stagedFiles(for: author)).resume()
        let uploaded = await store.uploadedJPEGs
        XCTAssertEqual(uploaded, [:], "a refused Photo is gone from the device too")
    }

    /// Its Entry has only just saved, so a refusal now isn't the unclaimed case: Retry stays.
    func testARefusalForAPhotoStagedThisSessionOffersRetry() async {
        let store = FakePhotoStore()
        let uploads = PhotoUploads(store: store, stagedFiles: stagedFiles(for: author))
        let photoID = uploads.stage(jpeg)
        await store.refuseUploads(of: [photoID])

        await uploads.upload([photoID])

        XCTAssertEqual(uploads.state(of: photoID), .failed)
        XCTAssertEqual(uploads.localJPEG(for: photoID), jpeg)
    }

    func testAnotherAccountNeverUploadsOrSeesThisAccountsStagedPhotos() async {
        let photoID = PhotoUploads(store: FakePhotoStore(), stagedFiles: stagedFiles(for: author)).stage(jpeg)

        let store = FakePhotoStore()
        let otherAccountsUploads = PhotoUploads(store: store, stagedFiles: stagedFiles(for: otherAccount))
        await otherAccountsUploads.resume()

        XCTAssertNil(otherAccountsUploads.state(of: photoID))
        XCTAssertNil(otherAccountsUploads.localJPEG(for: photoID))
        let uploaded = await store.uploadedJPEGs
        XCTAssertEqual(uploaded, [:])
    }

    /// Signing out, or Account Deletion, erases the Account's staged Photos from the device.
    func testForgettingAnAccountErasesOnlyItsStagedPhotos() async {
        let forgotten = PhotoUploads(store: FakePhotoStore(), stagedFiles: stagedFiles(for: author)).stage(jpeg)
        let kept = PhotoUploads(store: FakePhotoStore(), stagedFiles: stagedFiles(for: otherAccount)).stage(jpeg)

        StagedPhotoFiles.forget(author, under: stagedPhotosRoot)

        let authorsStore = FakePhotoStore()
        await PhotoUploads(store: authorsStore, stagedFiles: stagedFiles(for: author)).resume()
        let authorsUploads = await authorsStore.uploadedJPEGs
        XCTAssertNil(authorsUploads[forgotten])
        let othersStore = FakePhotoStore()
        await PhotoUploads(store: othersStore, stagedFiles: stagedFiles(for: otherAccount)).resume()
        let othersUploads = await othersStore.uploadedJPEGs
        XCTAssertEqual(othersUploads, [kept: jpeg])
    }

    /// A Photo staged this session is its screen's to upload once the Entry saves, not the
    /// resume's — which would send it before its Entry exists.
    func testResumingLeavesPhotosStagedThisSessionAlone() async {
        let store = FakePhotoStore()
        let uploads = PhotoUploads(store: store, stagedFiles: stagedFiles(for: author))
        let photoID = uploads.stage(jpeg)

        await uploads.resume()

        XCTAssertEqual(uploads.state(of: photoID), .staged)
        let uploaded = await store.uploadedJPEGs
        XCTAssertEqual(uploaded, [:])
    }

    private func stagedFiles(for accountID: AccountID) -> StagedPhotoFiles {
        StagedPhotoFiles(accountID: accountID, under: stagedPhotosRoot)
    }

    /// A Photo as `PhotoDownscale` sends it, large enough that its thumbnail is smaller.
    private func realJPEG() throws -> Data {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 1600, height: 1200)).image { context in
            UIColor.systemTeal.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 1600, height: 1200))
            UIColor.systemPink.setFill()
            context.fill(CGRect(x: 200, y: 200, width: 900, height: 600))
        }
        return try XCTUnwrap(PhotoDownscale.jpeg(from: image))
    }
}
