import SwiftUI
import XCTest
@testable import Curatr

/// How Neobrutalism draws its controls, and Curatr's rule for what casts a shadow (`CuratrElevation`).
final class ThemeDrawingTests: XCTestCase {
    private let everyRole: [CuratrShapeRole] = [.card, .panel, .pill, .field, .iconButton, .checkbox, .image, .indicator]
    private let drawing = CuratrDrawing.neobrutalism

    /// Gumroad's slight corners — 4pt, 2pt on a page dot, 8pt on a sheet — and a 2pt black border.
    func testNeobrutalismIsSlightlyRoundBorderedAndHard() {
        for role in everyRole where role != .indicator {
            XCTAssertEqual(drawing.corner(for: role), .radius(4), "\(role)")
        }
        XCTAssertEqual(drawing.corner(for: .indicator), .radius(2))
        XCTAssertEqual(drawing.sheetRadius, 8)
        XCTAssertEqual(drawing.borderWidth, 2)
        XCTAssertEqual(drawing.selectedBorderWidth, 3.5)
    }

    /// A press shrinks a control a little under your finger (#276): it never lifts it off a shadow
    /// or moves it.
    func testAPressShrinksAControlInPlace() {
        XCTAssertEqual(drawing.press.scale, 0.96)
    }

    /// Nothing you can press casts a shadow, pressed or not, and nor does a dialog or a card over a
    /// map: only a context menu does, hard and black.
    func testOnlyAMenuCastsAShadow() {
        let black = CuratrShadow(color: .black, radius: 0, x: 4, y: 4)
        XCTAssertNil(CuratrElevation.flat.shadow(in: drawing))
        XCTAssertNil(CuratrElevation.pressable.shadow(in: drawing))
        XCTAssertNil(CuratrElevation.floating.shadow(in: drawing))
        XCTAssertEqual(CuratrElevation.menu.shadow(in: drawing), black)
    }
}
