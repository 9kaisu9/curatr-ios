import XCTest
@testable import Curatr

/// Pins how long an in-app signed Photo URL lives (#101). Storage stops minting URLs the moment a
/// List is lost, but one already issued keeps serving its bytes until it expires — so this
/// lifetime is the window CONTEXT.md's Photo entry promises, and it's the Share Link page's too.
/// Signing itself needs a live backend and is covered by `SupabasePhotoStoreIntegrationTests`.
final class SupabasePhotoStoreTests: XCTestCase {
    func testAnInAppURLLivesFifteenMinutesTheSameAsALinksOwn() {
        XCTAssertEqual(SupabasePhotoStore.signedURLLifetime, 15 * 60)
        XCTAssertEqual(SupabasePhotoStore.signedURLLifetime, LinkPhotoStore.signedURLLifetime)
    }

    func testAURLIsReusedForTenOfItsFifteenMinutesSoNoneExpiresMidLoad() {
        XCTAssertEqual(SupabasePhotoStore.signedURLReuse, 10 * 60)
        XCTAssertEqual(SupabasePhotoStore.signedURLReuse, LinkPhotoStore.signedURLReuse)
    }
}
