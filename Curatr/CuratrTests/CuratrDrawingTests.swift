import SwiftUI
import XCTest
@testable import Curatr

/// How a theme draws its controls (#262): each role gives the theme's own value, so a theme with
/// square corners, a thick border and a hard shadow restyles every control without a screen knowing.
final class CuratrDrawingTests: XCTestCase {
    /// Nothing like today's look, so a role that ignored the theme would show.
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
        shadow: CuratrShadow(color: .black, radius: 0, x: 4, y: 4),
        press: CuratrPress(scale: 1, offset: CGSize(width: 3, height: 3))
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
        XCTAssertEqual(CuratrDrawing.today.corner(for: .nested(in: .card, by: 8)), .radius(17))
    }

    func testANestedCornerNeverGoesBelowSquare() {
        XCTAssertEqual(stress.corner(for: .nested(in: .card, by: 8)), .radius(0))
        XCTAssertEqual(stress.corner(for: .nested(in: .image, by: 8)), .radius(0))
    }

    func testAViewDrawsInTheThemeForItsAppearance() {
        // Neobrutalism is one look, light or dark.
        XCTAssertEqual(CuratrTheme.resolved(for: .light, override: nil).background, CuratrTheme.neobrutalism.background)
        XCTAssertEqual(CuratrTheme.resolved(for: .dark, override: nil).background, CuratrTheme.neobrutalism.background)
    }

    /// How #251 will switch themes live: one set on a view reaches everything under it.
    func testAnOverrideWinsOverTheAppearance() {
        let theme = CuratrTheme.light.drawn(stress)
        XCTAssertEqual(CuratrTheme.resolved(for: .dark, override: theme).drawing, stress)
        let drawn = CuratrTheme.resolved(for: .light, override: theme).drawing
        XCTAssertEqual(drawn.borderWidth, 3)
        XCTAssertEqual(drawn.selectedBorderWidth, 5)
        XCTAssertEqual(drawn.shadow, CuratrShadow(color: .black, radius: 0, x: 4, y: 4))
        XCTAssertEqual(drawn.press.offset, CGSize(width: 3, height: 3))
    }

    /// Today's look, as it was before shapes were roles, so moving them changed nothing on screen.
    func testBothThemesDrawTodaysLook() {
        for theme in [CuratrTheme.light, CuratrTheme.dark] {
            let drawing = theme.drawing
            XCTAssertEqual(drawing.corner(for: .card), .radius(25))
            XCTAssertEqual(drawing.corner(for: .panel), .radius(21))
            XCTAssertEqual(drawing.corner(for: .pill), .capsule)
            XCTAssertEqual(drawing.corner(for: .field), .capsule)
            XCTAssertEqual(drawing.corner(for: .iconButton), .circle)
            XCTAssertEqual(drawing.corner(for: .checkbox), .radius(6))
            XCTAssertEqual(drawing.corner(for: .image), .radius(14))
            XCTAssertEqual(drawing.corner(for: .indicator), .capsule)
            XCTAssertEqual(drawing.sheetRadius, 25)
            XCTAssertEqual(drawing.borderWidth, 0.5)
            XCTAssertEqual(drawing.selectedBorderWidth, 1.5)
            XCTAssertNil(drawing.shadow)
            XCTAssertEqual(drawing.press, CuratrPress(scale: 0.96))
        }
    }

    func testANestedCornerInsideARoundEndStaysRound() {
        var round = stress
        round.card = .capsule
        XCTAssertEqual(round.corner(for: .nested(in: .card, by: 8)), .capsule)
    }
}
