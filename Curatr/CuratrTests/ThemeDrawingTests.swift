import SwiftUI
import XCTest
@testable import Curatr

/// How each paid theme draws its controls, as chosen from the prototype (#251).
final class ThemeDrawingTests: XCTestCase {
    private let everyRole: [CuratrShapeRole] = [.card, .panel, .pill, .field, .iconButton, .checkbox, .image, .indicator]

    private func drawing(_ id: String) throws -> CuratrDrawing {
        try XCTUnwrap(ThemeChoice.withID(id)?.palettes.first).drawing
    }

    private func atRest(_ id: String) throws -> Color {
        try XCTUnwrap(ThemeChoice.withID(id)?.palettes.first).atRest
    }

    /// Square everywhere, images and checkboxes included, with a thick border and a hard shadow.
    func testBrutalistIsSquareThickAndHard() throws {
        let brutalist = try drawing("brutalist")
        for role in everyRole {
            XCTAssertEqual(brutalist.corner(for: role), .radius(0), "\(role)")
        }
        XCTAssertEqual(brutalist.sheetRadius, 0)
        XCTAssertEqual(brutalist.borderWidth, 2.5)
        XCTAssertEqual(brutalist.shadow, CuratrShadow(color: .black, radius: 0, x: 4, y: 4))
        XCTAssertEqual(brutalist.press.scale, 1)
        XCTAssertEqual(brutalist.press.offset, CGSize(width: 3, height: 3))
        XCTAssertEqual(brutalist.press.opacity, 1)
        XCTAssertEqual(try atRest("brutalist"), Color(hex: 0xFFFFFF))
    }

    /// No borders or shadows, small corners, and a press that fades.
    func testFlatIsBorderlessAndFades() throws {
        let flat = try drawing("flat")
        XCTAssertEqual(flat.corner(for: .card), .radius(10))
        XCTAssertEqual(flat.corner(for: .image), .radius(10))
        for role in [CuratrShapeRole.pill, .field, .iconButton, .checkbox] {
            XCTAssertEqual(flat.corner(for: role), .radius(8), "\(role)")
        }
        XCTAssertEqual(flat.borderWidth, 0)
        XCTAssertNil(flat.shadow)
        XCTAssertEqual(flat.press.scale, 1)
        XCTAssertEqual(flat.press.opacity, 0.6)
        XCTAssertEqual(try atRest("flat"), Color(hex: 0x2A3242))
    }

    /// Very round, with a soft shadow in place of borders, and a slow spring.
    func testSmoothIsRoundAndSoft() throws {
        let smooth = try drawing("smooth")
        XCTAssertEqual(smooth.corner(for: .card), .radius(32))
        XCTAssertEqual(smooth.corner(for: .field), .radius(26))
        XCTAssertEqual(smooth.corner(for: .image), .radius(18))
        XCTAssertEqual(smooth.corner(for: .pill), .capsule)
        XCTAssertEqual(smooth.corner(for: .iconButton), .circle)
        XCTAssertEqual(smooth.borderWidth, 0)
        XCTAssertEqual(smooth.shadow, CuratrShadow(color: Color(hex: 0x4B2E83).opacity(0.14), radius: 12, x: 0, y: 5))
        XCTAssertEqual(smooth.press.scale, 0.94)
        XCTAssertEqual(smooth.press.opacity, 1)
        XCTAssertEqual(try atRest("smooth"), Color(hex: 0xFFFFFF))
    }

    /// Where a drag will land is marked by a border, so it still shows in a theme that has none.
    func testEveryThemeMarksWhereADragWillLand() {
        for choice in ThemeChoice.all {
            for palette in choice.palettes {
                XCTAssertGreaterThan(palette.drawing.selectedBorderWidth, 0, choice.id)
            }
        }
    }

    /// Light, Dark and Follow System keep today's drawing.
    func testTheFreeChoicesDrawAsToday() {
        for choice in ThemeChoice.all where !choice.isPaid {
            for palette in choice.palettes {
                XCTAssertEqual(palette.drawing, .today, choice.id)
            }
        }
    }
}
