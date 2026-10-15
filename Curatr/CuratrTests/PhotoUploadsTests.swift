import UIKit
import XCTest
@testable import Curatr

/// `PhotoUploads` against `FakePhotoStore`: a Photo's bytes wait on-device until its Entry is
/// saved, then upload one by one, and a failure costs only that Photo a retry (CONTEXT.md, Photo).
@MainActor
final class PhotoUploadsTests: XCTestCase {
    private let jpeg = Data([0xFF, 0xD8, 0xFF, 0xE0])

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
