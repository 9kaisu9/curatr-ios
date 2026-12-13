import SwiftUI
import XCTest
@testable import Curatr

/// How Curatr's drawing gives each shape role its own corner (#262), so a change to the drawing
/// restyles every control without a screen knowing.
final class CuratrDrawingTests: XCTestCase {
    /// A different corner for every role, so a role that took another's would show.
    private let stress = CuratrDrawing(
        card: .radius(0),
        panel: .radius(1),
        pill: .radius(2),
        field: .radius(3),
        iconButton: .radius(4),
        checkbox: .radius(5),
        image: .radius(6),
        indicator: .radius(7),
        sheetRadius: 8,
        borderWidth: 3,
        selectedBorderWidth: 5,
        menuShadow: CuratrShadow(color: .black, radius: 0, x: 4, y: 4),
        press: CuratrPress(scale: 1)
    )

    func testEachRoleGivesTheThemesCorner() {
        XCTAssertEqual(stress.corner(for: .card), .radius(0))
        XCTAssertEqual(stress.corner(for: .panel), .radius(1))
        XCTAssertEqual(stress.corner(for: .pill), .radius(2))
        XCTAssertEqual(stress.corner(for: .field), .radius(3))
        XCTAssertEqual(stress.corner(for: .iconButton), .radius(4))
        XCTAssertEqual(stress.corner(for: .checkbox), .radius(5))
        XCTAssertEqual(stress.corner(for: .image), .radius(6))
        XCTAssertEqual(stress.corner(for: .indicator), .radius(7))
    }

    /// A List card's photo sits a mat inside the card, its corners following the card's.
    func testANestedCornerFollowsItsOuterCornerInward() {
        var round = stress
        round.card = .radius(25)
        XCTAssertEqual(round.corner(for: .nested(in: .card, by: 8)), .radius(17))
    }

    func testANestedCornerNeverGoesBelowSquare() {
        XCTAssertEqual(stress.corner(for: .nested(in: .card, by: 8)), .radius(0))
        XCTAssertEqual(stress.corner(for: .nested(in: .image, by: 8)), .radius(0))
    }

    /// Dark draws a thinner border, and its one shadow, a context menu's, white (#289). Light is as it was.
    func testEachAppearancesBordersAndMenuShadow() {
        let light = CuratrDrawing.neobrutalism(for: .light)
        XCTAssertEqual(light.borderWidth, 2)
        XCTAssertEqual(light.selectedBorderWidth, 3.5)
        XCTAssertEqual(light.menuShadow, CuratrShadow(color: .black, radius: 0, x: 4, y: 4))

        let dark = CuratrDrawing.neobrutalism(for: .dark)
        XCTAssertEqual(dark.borderWidth, 1.5)
        XCTAssertEqual(dark.selectedBorderWidth, 3)
        XCTAssertEqual(dark.menuShadow, CuratrShadow(color: .white, radius: 0, x: 4, y: 4))
        XCTAssertEqual(dark.corner(for: .card), light.corner(for: .card))
        XCTAssertNil(CuratrElevation.pressable.shadow(in: dark))
    }

    func testANestedCornerInsideARoundEndStaysRound() {
        var round = stress
        round.card = .capsule
        XCTAssertEqual(round.corner(for: .nested(in: .card, by: 8)), .capsule)
    }
}
