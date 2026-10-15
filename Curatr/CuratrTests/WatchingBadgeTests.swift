import XCTest
@testable import Curatr

/// A Watched List's card tells its two Permissions apart at a glance, so someone holding a view
/// grant on one List and an edit grant on another can see which is which. The badge is an icon
/// alone, so what it means is said to VoiceOver instead.
final class WatchingBadgeTests: XCTestCase {
    func testAViewOnlyListIsAnEye() {
        let badge = ListCardFace.Badge.watching(.view)

        XCTAssertEqual(badge.systemImage, "eye")
        XCTAssertEqual(badge.accessibilityLabel, "Watching")
    }

    func testAListTheAccountCanEditIsAPencilAndSaysSo() {
        let badge = ListCardFace.Badge.watching(.edit)

        XCTAssertEqual(badge.systemImage, "square.and.pencil")
        XCTAssertEqual(badge.accessibilityLabel, "Watching, can edit")
    }
}
