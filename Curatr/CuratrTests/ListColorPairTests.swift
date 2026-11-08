import SwiftUI
import XCTest
@testable import Curatr

/// A List's colours as they draw, in every registered theme (#251): an owner's chosen colour stays
/// as chosen, and one still on its default follows the viewer's theme as far as the List stays
/// readable on that theme's surface.
final class ListColorPairTests: XCTestCase {
    /// Every palette a viewer's device can draw in, with what to resolve it under.
    private var everyTheme: [(name: String, traits: UITraitCollection, palette: CuratrTheme)] {
        ThemeChoice.all.flatMap { choice -> [(String, UITraitCollection, CuratrTheme)] in
            let schemes: [ColorScheme] = choice.colorScheme.map { [$0] } ?? [.light, .dark]
            return schemes.map { scheme in
                let traits = UITraitCollection { traits in
                    traits.userInterfaceStyle = scheme == .dark ? .dark : .light
                    traits[CuratrThemeTrait.self] = choice.id
                }
                return ("\(choice.id) \(scheme)", traits, choice.palette(for: scheme))
            }
        }
    }

    /// A List left on white and black has no colours of its own to keep, so it follows the theme.
    func testTheDefaultPairDrawsInTheThemesColours() {
        let pair = ListColorPair(card: .defaultCard, font: .defaultFont)
        XCTAssertTrue(pair.cardIsDefault)
        XCTAssertTrue(pair.fontIsDefault)
        for theme in everyTheme {
            XCTAssertEqual(hex(pair.drawnCard, theme.traits), hex(theme.palette.surface), theme.name)
            XCTAssertEqual(hex(pair.drawnFont, theme.traits), hex(theme.palette.text), theme.name)
            XCTAssertEqual(pair.statusBar(in: theme.palette), .ground, theme.name)
        }
    }

    func testChosenColoursDrawAsTheOwnerChoseInEveryTheme() {
        let pair = ListColorPair(card: .teal, font: .white)
        XCTAssertFalse(pair.cardIsDefault)
        XCTAssertFalse(pair.fontIsDefault)
        for theme in everyTheme {
            XCTAssertEqual(hex(pair.drawnCard, theme.traits), 0x5CCCCC, theme.name)
            XCTAssertEqual(hex(pair.drawnFont, theme.traits), 0xFFFFFF, theme.name)
        }
    }

    /// Choosing a font that reads on the theme's card mustn't turn the untouched card white under it.
    func testAnUntouchedCardFollowsTheThemeUnderAChosenFontThatReadsThere() {
        let pair = ListColorPair(card: .defaultCard, font: .red)
        for theme in everyTheme {
            XCTAssertEqual(hex(pair.drawnCard, theme.traits), hex(theme.palette.surface), theme.name)
            XCTAssertEqual(hex(pair.drawnFont, theme.traits), 0xCC5C5C, theme.name)
        }
    }

    /// Navy text can't be read on a dark theme's card, so there that List keeps the white card it
    /// was made with; on a light theme's it reads, so the card follows.
    func testAnUntouchedCardStaysWhiteUnderAFontTooDarkForTheThemesCard() throws {
        let navy = ListColor(hex: "#1B2A49")!
        let pair = ListColorPair(card: .defaultCard, font: navy)
        for id in ["dark", "flat"] {
            let theme = try XCTUnwrap(everyTheme.first { $0.name.hasPrefix(id) })
            XCTAssertEqual(hex(pair.drawnCard, theme.traits), 0xFFFFFF, id)
            XCTAssertEqual(pair.statusBar(in: theme.palette), .black, id)
        }
        for id in ["light", "brutalist", "smooth"] {
            let theme = try XCTUnwrap(everyTheme.first { $0.name.hasPrefix(id) })
            XCTAssertEqual(hex(pair.drawnCard, theme.traits), hex(theme.palette.surface), id)
            XCTAssertEqual(pair.statusBar(in: theme.palette), .ground, id)
        }
        for theme in everyTheme {
            XCTAssertEqual(hex(pair.drawnFont, theme.traits), 0x1B2A49, theme.name)
        }
    }

    /// An untouched font is black or white, whichever reads on the card chosen, in every theme: the
    /// theme's text could be lost on yellow, or on a black card.
    func testAnUntouchedFontReadsAgainstAChosenCard() {
        let cases: [(ListColor, UInt32)] = [
            (.yellow, 0x000000), (.teal, 0x000000), (.black, 0xFFFFFF), (ListColor(hex: "#1B2A49")!, 0xFFFFFF),
        ]
        for (card, font) in cases {
            for theme in everyTheme {
                XCTAssertEqual(hex(ListColorPair(card: card, font: .defaultFont).drawnFont, theme.traits), font, "\(card.hex) \(theme.name)")
            }
        }
    }

    func testTheStatusBarOverAChosenCardReadsAgainstThatCard() {
        for theme in everyTheme {
            XCTAssertEqual(ListColorPair(card: .black, font: .white).statusBar(in: theme.palette), .white, theme.name)
            XCTAssertEqual(ListColorPair(card: .teal, font: .white).statusBar(in: theme.palette), .black, theme.name)
        }
    }

    private func hex(_ color: Color, _ traits: UITraitCollection? = nil) -> UInt32 {
        var uiColor = UIColor(color)
        if let traits { uiColor = uiColor.resolvedColor(with: traits) }
        var (red, green, blue, alpha): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        uiColor.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        func byte(_ component: CGFloat) -> UInt32 { UInt32((component * 255).rounded()) }
        return byte(red) << 16 | byte(green) << 8 | byte(blue)
    }
}
