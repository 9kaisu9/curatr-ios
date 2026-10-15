import XCTest
@testable import Curatr

/// `CachingPhotoStore` over a store that counts what it's asked to sign: a Photo's signed URL is
/// reused while it's still good, so the URL — and with it whatever the device cached under it —
/// stays the same, rather than every appearance of a Photo costing a fresh signing round trip.
final class CachingPhotoStoreTests: XCTestCase {
    private let photo = PhotoID()
    private let other = PhotoID()

    func testAPhotoSignedRecentlyIsServedTheSameURLWithoutAskingAgain() async throws {
        let base = SigningSpy()
        let store = CachingPhotoStore(base: base, reuseFor: 50 * 60, now: { Date(timeIntervalSince1970: 0) })

        let first = try await store.signedURLs(for: [photo])
        let second = try await store.signedURLs(for: [photo])

        XCTAssertEqual(second, first)
        let requests = await base.requests
        XCTAssertEqual(requests, [[photo]])
    }

    func testAPhotoIsSignedAfreshOnceItsURLIsTooOldToReuse() async throws {
        let base = SigningSpy()
        let clock = Clock()
        let store = CachingPhotoStore(base: base, reuseFor: 50 * 60, now: { clock.now })

        let first = try await store.signedURLs(for: [photo])
        clock.now += 50 * 60
        let second = try await store.signedURLs(for: [photo])

        XCTAssertNotEqual(second[photo], first[photo])
        let requests = await base.requests
        XCTAssertEqual(requests, [[photo], [photo]])
    }

    func testOnlyPhotosWithoutAGoodURLAreSentToBeSignedInOneRequest() async throws {
        let base = SigningSpy()
        let store = CachingPhotoStore(base: base, reuseFor: 50 * 60, now: { Date(timeIntervalSince1970: 0) })
        let third = PhotoID()

        let first = try await store.signedURLs(for: [photo])
        let both = try await store.signedURLs(for: [photo, other, third])

        XCTAssertEqual(both[photo], first[photo])
        XCTAssertNotNil(both[other])
        XCTAssertNotNil(both[third])
        let requests = await base.requests
        XCTAssertEqual(requests.count, 2)
        XCTAssertEqual(Set(requests[1]), [other, third])
    }

    func testUploadingAPhotoForgetsItsURLSoItsNewBytesAreFetched() async throws {
        let base = SigningSpy()
        let store = CachingPhotoStore(base: base, reuseFor: 50 * 60, now: { Date(timeIntervalSince1970: 0) })

        let before = try await store.signedURLs(for: [photo])
        try await store.upload(Data([0xFF, 0xD8]), for: photo)
        let after = try await store.signedURLs(for: [photo])

        XCTAssertNotEqual(after[photo], before[photo])
        let uploaded = await base.uploaded
        XCTAssertEqual(uploaded, [photo])
    }

    /// A Photo the store couldn't sign — no bytes yet, or not visible — may be signable a moment
    /// later, once its upload lands, so its absence isn't remembered.
    func testAPhotoTheStoreCouldNotSignIsAskedForAgainNextTime() async throws {
        let base = SigningSpy(unsignable: [photo])
        let store = CachingPhotoStore(base: base, reuseFor: 50 * 60, now: { Date(timeIntervalSince1970: 0) })

        let first = try await store.signedURLs(for: [photo])
        let second = try await store.signedURLs(for: [photo])

        XCTAssertEqual(first, [:])
        XCTAssertEqual(second, [:])
        let requests = await base.requests
        XCTAssertEqual(requests, [[photo], [photo]])
    }

    func testAPhotosThumbnailAndItsFullBytesHaveTheirOwnURLs() async throws {
        let base = SigningSpy()
        let store = CachingPhotoStore(base: base, reuseFor: 50 * 60, now: { Date(timeIntervalSince1970: 0) })

        let full = try await store.signedURLs(for: [photo], as: .full)
        let thumbnail = try await store.signedURLs(for: [photo], as: .thumbnail)
        let thumbnailAgain = try await store.signedURLs(for: [photo], as: .thumbnail)

        XCTAssertNotEqual(thumbnail[photo], full[photo])
        XCTAssertEqual(thumbnailAgain, thumbnail)
        let renditions = await base.renditions
        XCTAssertEqual(renditions, [.full, .thumbnail])
    }

    func testUploadingAThumbnailForgetsOnlyTheThumbnailsURL() async throws {
        let base = SigningSpy()
        let store = CachingPhotoStore(base: base, reuseFor: 50 * 60, now: { Date(timeIntervalSince1970: 0) })
        let full = try await store.signedURLs(for: [photo], as: .full)
        let thumbnail = try await store.signedURLs(for: [photo], as: .thumbnail)

        try await store.upload(Data([0xFF, 0xD8]), for: photo, as: .thumbnail)

        let fullAfter = try await store.signedURLs(for: [photo], as: .full)
        let thumbnailAfter = try await store.signedURLs(for: [photo], as: .thumbnail)
        XCTAssertEqual(fullAfter, full)
        XCTAssertNotEqual(thumbnailAfter, thumbnail)
    }

    func testAskingForNothingAsksTheStoreForNothing() async throws {
        let base = SigningSpy()
        let store = CachingPhotoStore(base: base, reuseFor: 50 * 60, now: { Date(timeIntervalSince1970: 0) })

        let urls = try await store.signedURLs(for: [])

        XCTAssertEqual(urls, [:])
        let requests = await base.requests
        XCTAssertEqual(requests, [])
    }
}

/// A `PhotoStore` that signs every Photo with a URL unique to that request, recording what it was
/// asked for.
private actor SigningSpy: PhotoStore {
    private(set) var requests: [[PhotoID]] = []
    private(set) var renditions: [PhotoRendition] = []
    private(set) var uploaded: [PhotoID] = []
    private let unsignable: Set<PhotoID>

    init(unsignable: Set<PhotoID> = []) {
        self.unsignable = unsignable
    }

    func upload(_ jpeg: Data, for photoID: PhotoID, as rendition: PhotoRendition) async throws {
        uploaded.append(photoID)
    }

    func signedURLs(for photoIDs: [PhotoID], as rendition: PhotoRendition) async throws -> [PhotoID: URL] {
        requests.append(photoIDs)
        renditions.append(rendition)
        var urls: [PhotoID: URL] = [:]
        for photoID in photoIDs where !unsignable.contains(photoID) {
            urls[photoID] = URL(string: "https://storage.test/\(rendition.objectName(for: photoID))?token=\(requests.count)")!
        }
        return urls
    }
}

private final class Clock: @unchecked Sendable {
    var now = Date(timeIntervalSince1970: 0)
}
