import SwiftUI
import XCTest
@testable import Curatr

/// How Neobrutalism draws its controls, and Curatr's rule for what casts a shadow (`CuratrElevation`).
final class ThemeDrawingTests: XCTestCase {
    private let everyRole: [CuratrShapeRole] = [.card, .panel, .pill, .field, .iconButton, .checkbox, .image, .indicator]
    private let drawing = CuratrDrawing.neobrutalism

    /// Gumroad's slight corners — 4pt, 2pt on a page dot, 8pt on a sheet — a 2pt black border, and
    /// one hard black shadow, the same on a context menu.
    func testNeobrutalismIsSlightlyRoundBorderedAndHard() {
        for role in everyRole where role != .indicator {
            XCTAssertEqual(drawing.corner(for: role), .radius(4), "\(role)")
        }
        XCTAssertEqual(drawing.corner(for: .indicator), .radius(2))
        XCTAssertEqual(drawing.sheetRadius, 8)
        XCTAssertEqual(drawing.borderWidth, 2)
        XCTAssertEqual(drawing.selectedBorderWidth, 3.5)
        XCTAssertEqual(drawing.shadow, CuratrShadow(color: .black, radius: 0, x: 4, y: 4))
        XCTAssertEqual(drawing.floatingShadow, drawing.shadow)
    }

    /// A press pops a control out of the page exactly off its shadow: it lifts by the shadow's
    /// offset, the other way, so the shadow shows where the control was. One with no shadow
    /// shrinks a little instead.
    func testAPressPopsOutOffTheShadow() throws {
        let shadow = try XCTUnwrap(drawing.shadow)
        XCTAssertTrue(drawing.press.popsOut)
        XCTAssertFalse(drawing.press.sinksIntoShadow)
        XCTAssertEqual(drawing.press.offset, CGSize(width: -shadow.x, height: -shadow.y))
        XCTAssertEqual(drawing.press.scale, 1)
        XCTAssertEqual(drawing.press.shrinkScale, 0.96)
        XCTAssertEqual(drawing.press.opacity, 1)
    }

    /// A theme with no deeper shadow of its own floats things on its one shadow, and today's look
    /// keeps its shadowless, springy press.
    func testOtherDrawingsKeepTheirOwnPress() {
        XCTAssertNil(CuratrDrawing.today.floatingShadow)
        XCTAssertFalse(CuratrDrawing.today.press.sinksIntoShadow)
        XCTAssertFalse(CuratrDrawing.today.press.popsOut)
    }
}
