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
        let first = await cache.image(for: photo, from: store)
        let second = await cache.image(for: photo, from: store)

        XCTAssertNotNil(first)
        XCTAssertNotNil(second)
        XCTAssertNotNil(cache.cachedImage(for: photo))
        XCTAssertEqual(fetches.count, 1)
    }

    func testAPhotoTheStoreCannotSignHasNoImage() async {
        let store = FakePhotoStore()
        let photo = PhotoID()
        let fetches = FetchCounter()
        let cache = PhotoImageCache(fetch: fetches.fetch)

        let image = await cache.image(for: photo, from: store)

        XCTAssertNil(image)
        XCTAssertNil(cache.cachedImage(for: photo))
        XCTAssertEqual(fetches.count, 0)
    }

    func testBytesThatAreNotAPictureAreNotKept() async throws {
        let store = FakePhotoStore()
        let photo = PhotoID()
        try await store.upload(Data([0x00, 0x01]), for: photo)
        let cache = PhotoImageCache(fetch: FetchCounter().fetch)

        let image = await cache.image(for: photo, from: store)

        XCTAssertNil(image)
        XCTAssertNil(cache.cachedImage(for: photo))
    }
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
