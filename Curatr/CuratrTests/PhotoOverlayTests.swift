import XCTest
@testable import Curatr

/// What a Photo shows over its picture (#149): this device's upload progress or Retry where it
/// holds the bytes, and "didn't upload" — only where the Photo can be removed — for one whose bytes
/// nobody holds.
final class PhotoOverlayTests: XCTestCase {
    func testAPhotoUploadingFromThisDeviceShowsItsProgress() {
        XCTAssertEqual(PhotoOverlay(uploadState: .uploading, lookup: nil, isRemovable: true), .uploading)
    }

    func testAPhotoThisDeviceFailedToUploadOffersRetry() {
        XCTAssertEqual(PhotoOverlay(uploadState: .failed, lookup: nil, isRemovable: true), .retry)
    }

    func testARemovablePhotoTheStoreHasNoCopyOfShowsItDidNotUpload() {
        XCTAssertEqual(PhotoOverlay(uploadState: nil, lookup: .notStored, isRemovable: true), .notUploaded)
    }

    /// Watchers, the Entry screen: they keep today's plain placeholder.
    func testAPhotoThatCannotBeRemovedFromHereShowsNothingOverItsPlaceholder() {
        XCTAssertEqual(PhotoOverlay(uploadState: nil, lookup: .notStored, isRemovable: false), .none)
    }

    /// Offline, or still being fetched: nothing is known about the bytes yet.
    func testAPhotoNotYetLookedUpOrUnavailableShowsNothing() {
        XCTAssertEqual(PhotoOverlay(uploadState: nil, lookup: nil, isRemovable: true), .none)
        XCTAssertEqual(PhotoOverlay(uploadState: nil, lookup: .unavailable, isRemovable: true), .none)
    }

    func testAStagedOrUploadedPhotoShowsNothing() {
        XCTAssertEqual(PhotoOverlay(uploadState: .staged, lookup: nil, isRemovable: true), .none)
        XCTAssertEqual(PhotoOverlay(uploadState: .uploaded, lookup: nil, isRemovable: true), .none)
    }
}
