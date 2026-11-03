import SwiftUI
import UIKit
import XCTest
@testable import Curatr

/// `PhotoImageCache` against `FakePhotoStore`: a Photo fetched once is shown from memory after,
/// so going back to a screen doesn't wait on the network for pictures it already showed.
final class PhotoImageCacheTests: XCTestCase {
    private let png = UIGraphicsImageRenderer(size: CGSize(width: 2, height: 2)).pngData { context in
        UIColor.red.setFill()
        context.fill(CGRect(x: 0, y: 0, width: 2, height: 2))
    }

    func testAFetchedPhotoIsKeptAndShownAgainWithoutFetching() async throws {
        let store = FakePhotoStore()
        let photo = PhotoID()
        try await store.upload(png, for: photo)
        let fetches = FetchCounter()
        let cache = PhotoImageCache(fetch: fetches.fetch)

        XCTAssertNil(cache.cachedImage(for: photo))
        let first = await cache.lookUp(photo, in: store).image
        let second = await cache.lookUp(photo, in: store).image

        XCTAssertNotNil(first)
        XCTAssertNotNil(second)
        XCTAssertNotNil(cache.cachedImage(for: photo))
        XCTAssertEqual(fetches.count, 1)
    }

    /// Tiles are most of where a Photo shows, so its thumbnail is what's fetched by default — tens
    /// of KB rather than the full Photo's hundreds.
    func testAPhotoIsShownFromItsThumbnail() async throws {
        let store = FakePhotoStore()
        let photo = PhotoID()
        try await store.upload(image(width: 40, height: 30), for: photo, as: .full)
        try await store.upload(image(width: 4, height: 3), for: photo, as: .thumbnail)
        let cache = PhotoImageCache(fetch: FetchCounter().fetch)

        let shown = await cache.lookUp(photo, in: store).image

        XCTAssertEqual(shown.map(pixelSize), CGSize(width: 4, height: 3))
    }

    /// A picture too big for a thumbnail (`HeroPhoto`) gets the full bytes, kept apart from the
    /// thumbnail, and shows them at once when it comes back.
    func testAFullImageIsTheFullBytesAndIsKeptApartFromTheThumbnail() async throws {
        let store = FakePhotoStore()
        let photo = PhotoID()
        try await store.upload(image(width: 40, height: 30), for: photo, as: .full)
        try await store.upload(image(width: 4, height: 3), for: photo, as: .thumbnail)
        let fetches = FetchCounter()
        let cache = PhotoImageCache(fetch: fetches.fetch)

        XCTAssertNil(cache.cachedFullImage(for: photo))
        _ = await cache.lookUp(photo, in: store)
        XCTAssertNil(cache.cachedFullImage(for: photo))

        let full = await cache.fullImage(for: photo, in: store)
        let again = await cache.fullImage(for: photo, in: store)

        XCTAssertEqual(full.map(pixelSize), CGSize(width: 40, height: 30))
        XCTAssertEqual(again.map(pixelSize), CGSize(width: 40, height: 30))
        XCTAssertEqual(cache.cachedFullImage(for: photo).map(pixelSize), CGSize(width: 40, height: 30))
        XCTAssertEqual(cache.cachedImage(for: photo).map(pixelSize), CGSize(width: 4, height: 3))
        XCTAssertEqual(fetches.count, 2)
    }

    /// A Photo stored before thumbnails existed, or whose thumbnail didn't arrive, still shows.
    func testAPhotoWithNoThumbnailIsShownFromItsFullBytes() async throws {
        let store = FakePhotoStore()
        let photo = PhotoID()
        try await store.upload(image(width: 40, height: 30), for: photo, as: .full)
        let cache = PhotoImageCache(fetch: FetchCounter().fetch)

        let shown = await cache.lookUp(photo, in: store).image

        XCTAssertEqual(shown.map(pixelSize), CGSize(width: 40, height: 30))
    }

    func testAPhotoTheStoreCannotSignHasNoImage() async {
        let store = FakePhotoStore()
        let photo = PhotoID()
        let fetches = FetchCounter()
        let cache = PhotoImageCache(fetch: fetches.fetch)

        let image = await cache.lookUp(photo, in: store).image

        XCTAssertNil(image)
        XCTAssertNil(cache.cachedImage(for: photo))
        XCTAssertEqual(fetches.count, 0)
    }

    /// The store answered and has neither copy: the Photo's bytes never reached Storage (#149).
    func testAPhotoTheStoreHasNoCopyOfIsNotStored() async {
        let cache = PhotoImageCache(fetch: FetchCounter().fetch)

        let lookup = await cache.lookUp(PhotoID(), in: FakePhotoStore())

        XCTAssertEqual(lookup, .notStored)
    }

    /// The store couldn't be asked — offline, say — so nothing is known about the bytes.
    func testAPhotoTheStoreCouldNotBeAskedAboutIsUnavailable() async {
        let cache = PhotoImageCache(fetch: FetchCounter().fetch)

        let lookup = await cache.lookUp(PhotoID(), in: UnreachablePhotoStore())

        XCTAssertEqual(lookup, .unavailable)
    }

    /// Signed, so the bytes are there; only fetching them failed this time.
    func testAPhotoWhoseFetchFailedIsUnavailable() async throws {
        let store = FakePhotoStore()
        let photo = PhotoID()
        try await store.upload(png, for: photo)
        let cache = PhotoImageCache(fetch: { _ in throw URLError(.notConnectedToInternet) })

        let lookup = await cache.lookUp(photo, in: store)

        XCTAssertEqual(lookup, .unavailable)
    }

    /// A thumbnail request that failed doesn't stop the full bytes being shown.
    func testAPhotoWhoseThumbnailCouldNotBeSignedIsShownFromItsFullBytes() async throws {
        let store = FakePhotoStore()
        let photo = PhotoID()
        try await store.upload(png, for: photo)
        let cache = PhotoImageCache(fetch: FetchCounter().fetch)

        let lookup = await cache.lookUp(photo, in: ThumbnailsUnreachable(base: store))

        XCTAssertNotNil(lookup.image)
    }

    /// Whether a thumbnail exists wasn't learned, so a missing full copy alone doesn't make the
    /// Photo not stored.
    func testAPhotoWhoseThumbnailCouldNotBeSignedAndHasNoFullBytesIsUnavailable() async {
        let cache = PhotoImageCache(fetch: FetchCounter().fetch)

        let lookup = await cache.lookUp(PhotoID(), in: ThumbnailsUnreachable(base: FakePhotoStore()))

        XCTAssertEqual(lookup, .unavailable)
    }

    func testAStoredPhotoLooksUpAsItsImage() async throws {
        let store = FakePhotoStore()
        let photo = PhotoID()
        try await store.upload(png, for: photo)
        let cache = PhotoImageCache(fetch: FetchCounter().fetch)

        let lookup = await cache.lookUp(photo, in: store)

        XCTAssertNotNil(lookup.image)
    }

    func testBytesThatAreNotAPictureAreNotKept() async throws {
        let store = FakePhotoStore()
        let photo = PhotoID()
        try await store.upload(Data([0x00, 0x01]), for: photo)
        let cache = PhotoImageCache(fetch: FetchCounter().fetch)

        let image = await cache.lookUp(photo, in: store).image

        XCTAssertNil(image)
        XCTAssertNil(cache.cachedImage(for: photo))
    }
}

private func image(width: Int, height: Int) -> Data {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).pngData { context in
        UIColor.blue.setFill()
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
    }
}

private func pixelSize(_ image: UIImage) -> CGSize {
    CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
}

/// Reads a URL's bytes from disk (`FakePhotoStore` signs file URLs), counting each read.
private final class FetchCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var reads = 0

    var count: Int { lock.withLock { reads } }

    var fetch: @Sendable (URL) async throws -> Data {
        { [self] url in
            lock.withLock { reads += 1 }
            return try Data(contentsOf: url)
        }
    }
}

/// A `PhotoStore` that can't be reached: every request throws.
private struct UnreachablePhotoStore: PhotoStore {
    func upload(_ jpeg: Data, for photoID: PhotoID, as rendition: PhotoRendition) async throws {
        throw URLError(.notConnectedToInternet)
    }

    func signedURLs(for photoIDs: [PhotoID], as rendition: PhotoRendition) async throws -> [PhotoID: URL] {
        throw URLError(.notConnectedToInternet)
    }
}

/// Passes everything to `base` except thumbnail signing, which throws.
private struct ThumbnailsUnreachable: PhotoStore {
    let base: PhotoStore

    func upload(_ jpeg: Data, for photoID: PhotoID, as rendition: PhotoRendition) async throws {
        try await base.upload(jpeg, for: photoID, as: rendition)
    }

    func signedURLs(for photoIDs: [PhotoID], as rendition: PhotoRendition) async throws -> [PhotoID: URL] {
        if rendition == .thumbnail { throw URLError(.timedOut) }
        return try await base.signedURLs(for: photoIDs, as: rendition)
    }
}

/// `PhotoImage` on screen: a tile fetches only the thumbnail, and a big picture the full bytes too.
@MainActor
final class PhotoImageRenditionTests: XCTestCase {
    func testABigPictureFetchesTheFullBytes() async throws {
        let (cache, photo) = try await show(showsFullBytes: true) { cache, photo in
            cache.cachedFullImage(for: photo) != nil
        }

        XCTAssertEqual(cache.cachedFullImage(for: photo).map(pixelSize), CGSize(width: 40, height: 30))
    }

    func testATileFetchesOnlyTheThumbnail() async throws {
        let (cache, photo) = try await show(showsFullBytes: false) { cache, photo in
            cache.cachedImage(for: photo) != nil
        }

        XCTAssertEqual(cache.cachedImage(for: photo).map(pixelSize), CGSize(width: 4, height: 3))
        XCTAssertNil(cache.cachedFullImage(for: photo))
    }

    /// Puts a `PhotoImage` in a window, and waits until `isDone`, then a moment more for anything
    /// it shouldn't have gone on to fetch.
    private func show(
        showsFullBytes: Bool,
        until isDone: (PhotoImageCache, PhotoID) -> Bool
    ) async throws -> (PhotoImageCache, PhotoID) {
        let store = FakePhotoStore()
        let photo = PhotoID()
        try await store.upload(image(width: 40, height: 30), for: photo, as: .full)
        try await store.upload(image(width: 4, height: 3), for: photo, as: .thumbnail)
        let cache = PhotoImageCache(fetch: FetchCounter().fetch)

        let view = PhotoImage(photoID: photo, showsFullBytes: showsFullBytes) { Color.clear }
            .environment(PhotoUploads(store: store))
            .environment(\.photoStore, store)
            .environment(\.photoImageCache, cache)
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: view)
        window.isHidden = false
        defer { window.isHidden = true }

        for _ in 0..<100 where !isDone(cache, photo) {
            try await Task.sleep(for: .milliseconds(50))
        }
        try await Task.sleep(for: .milliseconds(300))
        return (cache, photo)
    }
}
