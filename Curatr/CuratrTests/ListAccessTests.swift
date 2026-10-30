import XCTest
@testable import Curatr

final class ListAccessTests: XCTestCase {
    func testAListReachedThroughAGrantIsLeftAndOneReachedThroughItsShareLinkIsStoppedWatching() {
        XCTAssertEqual(ListAccess.watching(.edit, invited: true).departure, .leave)
        XCTAssertEqual(ListAccess.watching(.view, invited: true).departure, .leave)
        XCTAssertEqual(ListAccess.watching(.view, invited: false).departure, .stopWatching)
    }

    func testAnOwnerHasNothingToLeave() {
        XCTAssertNil(ListAccess.owner.departure)
    }

    func testOnlyAViewWatcherCantChangeEntries() {
        XCTAssertTrue(ListAccess.owner.canEditEntries)
        XCTAssertTrue(ListAccess.watching(.edit, invited: true).canEditEntries)
        XCTAssertFalse(ListAccess.watching(.view, invited: true).canEditEntries)
        XCTAssertFalse(ListAccess.watching(.view, invited: false).canEditEntries)
    }

    func testAnOwnerCanEditShareAndDeleteTheirList() {
        XCTAssertEqual(ListAccess.owner.listActions, [.edit, .share, .delete])
    }

    func testAWatcherCanOnlyGiveTheListUp() {
        XCTAssertEqual(ListAccess.watching(.edit, invited: true).listActions, [.depart(.leave)])
        XCTAssertEqual(ListAccess.watching(.view, invited: false).listActions, [.depart(.stopWatching)])
    }
}
