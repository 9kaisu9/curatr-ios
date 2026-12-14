import UIKit
import XCTest
@testable import Curatr

/// A List's symbol drawn as a sticker (#274): the glyph in its ink with a solid black border
/// hugging it, lifted on a black extrusion down and to the right — read back pixel by pixel from a
/// filled circle, whose edge is easy to find. A dark glyph drops the border for a halo of card colour.
final class ListSymbolStickerTests: XCTestCase {
    private let side: CGFloat = 120
    private let red = UIColor(red: 1, green: 0, blue: 0, alpha: 1)
    private let blue = UIColor(red: 0, green: 0, blue: 1, alpha: 1)

    func testTheGlyphIsInTheInkWithABlackBorderHuggingIt() throws {
        let sticker = try XCTUnwrap(ListSymbolSticker.image(symbol: "circle", side: side, scale: 1, glyph: red, card: blue, rim: .black, gapsGlyph: false))
        let pixels = Pixels(sticker)
        let centre = pixels.glyphCentre()

        XCTAssertEqual(pixels[centre], .red)
        let edge = pixels.lastPixel(of: .red, rightFrom: centre)
        // One anti-aliased pixel where glyph and border meet, then black.
        XCTAssertEqual(pixels[CGPoint(x: edge.x + 2, y: edge.y)], .black, "the border starts right at the glyph's edge")
        let border = ListSymbolSticker.Metrics(side: side).border
        XCTAssertEqual(pixels[CGPoint(x: edge.x + border - 1, y: edge.y)], .black, "the border is solid all the way across")
    }

    func testTheExtrusionFallsDownAndToTheRightOnly() throws {
        let sticker = try XCTUnwrap(ListSymbolSticker.image(symbol: "circle", side: side, scale: 1, glyph: red, card: blue, rim: .black, gapsGlyph: false))
        let pixels = Pixels(sticker)
        let centre = pixels.glyphCentre()

        let downRight = pixels.reach(from: centre, stepping: CGPoint(x: 1, y: 1))
        let upLeft = pixels.reach(from: centre, stepping: CGPoint(x: -1, y: -1))
        let depth = ListSymbolSticker.Metrics(side: side).depth
        XCTAssertGreaterThanOrEqual(downRight - upLeft, Int(depth) - 2, "the extrusion adds its depth down and to the right")
        let downLeft = pixels.reach(from: centre, stepping: CGPoint(x: -1, y: 1))
        let upRight = pixels.reach(from: centre, stepping: CGPoint(x: 1, y: -1))
        XCTAssertLessThanOrEqual(abs(downLeft - upLeft), 2, "nothing extra up or to the left")
        XCTAssertLessThanOrEqual(abs(upRight - upLeft), 2, "nothing extra up or to the left")
    }

    /// A black glyph against a black border would be one blob: it drops the border, and a halo of
    /// card colour sets it off from its extrusion, which shows past the halo only as a thin rim.
    func testADarkGlyphHasAHaloOfCardColourInsteadOfABorder() throws {
        let sticker = try XCTUnwrap(ListSymbolSticker.image(symbol: "circle", side: side, scale: 1, glyph: .black, card: blue, rim: .black, gapsGlyph: true))
        let pixels = Pixels(sticker)
        let metrics = ListSymbolSticker.Metrics(side: side)
        let centre = CGPoint(x: (sticker.size.width - metrics.depth) / 2, y: (sticker.size.height - metrics.depth) / 2)

        XCTAssertEqual(pixels.run(rightFrom: centre), [.black, .blue, .black, .clear], "glyph, halo, extrusion, then nothing")
        let leftward = pixels.widths(leftFrom: centre)
        XCTAssertEqual(leftward.map { $0.ink }, [.black, .blue, .black, .clear], "glyph, halo, rim, then nothing")
        XCTAssertLessThanOrEqual(leftward[2].width, Int(metrics.border - metrics.gap) + 1, "only a thin rim, not a border, up and to the left")
    }

    /// On a dark card the border and extrusion are white (#289), and a light glyph drops its border for
    /// a halo of card colour, as a dark one does on black.
    func testOnADarkCardTheRimIsWhiteAndALightGlyphHasAHalo() throws {
        let bordered = try XCTUnwrap(ListSymbolSticker.image(symbol: "circle", side: side, scale: 1, glyph: red, card: .black, rim: .white, gapsGlyph: false))
        let pixels = Pixels(bordered)
        XCTAssertEqual(pixels.run(rightFrom: pixels.glyphCentre()), [.red, .white, .clear])

        let haloed = try XCTUnwrap(ListSymbolSticker.image(symbol: "circle", side: side, scale: 1, glyph: .white, card: blue, rim: .white, gapsGlyph: true))
        let metrics = ListSymbolSticker.Metrics(side: side)
        let centre = CGPoint(x: (haloed.size.width - metrics.depth) / 2, y: (haloed.size.height - metrics.depth) / 2)
        XCTAssertEqual(Pixels(haloed).run(rightFrom: centre), [.white, .blue, .white, .clear], "glyph, halo, extrusion, then nothing")
    }

    /// Stickers are kept once drawn, so one in another rim colour is drawn afresh, not handed back.
    func testAStickerInAnotherRimIsDrawnAfresh() throws {
        let black = try XCTUnwrap(ListSymbolSticker.image(symbol: "circle", side: side, scale: 1, glyph: red, card: blue, rim: .black, gapsGlyph: false))
        let white = try XCTUnwrap(ListSymbolSticker.image(symbol: "circle", side: side, scale: 1, glyph: red, card: blue, rim: .white, gapsGlyph: false))
        XCTAssertEqual(Pixels(black).run(rightFrom: Pixels(black).glyphCentre()), [.red, .black, .clear])
        XCTAssertEqual(Pixels(white).run(rightFrom: Pixels(white).glyphCentre()), [.red, .white, .clear])
    }

    func testAGlyphThatShowsAgainstBlackHasNoGap() throws {
        let sticker = try XCTUnwrap(ListSymbolSticker.image(symbol: "circle", side: side, scale: 1, glyph: red, card: blue, rim: .black, gapsGlyph: false))
        let pixels = Pixels(sticker)

        XCTAssertEqual(pixels.run(rightFrom: pixels.glyphCentre()), [.red, .black, .clear])
    }

    /// Where the sticker's ink starts from its square's left edge, so a card can line its border up
    /// with the text under it: the column where the border begins, with nothing to its left. A
    /// narrower glyph starts further in.
    func testTheLeadingInsetIsWhereTheStickersInkStarts() throws {
        let sticker = try XCTUnwrap(ListSymbolSticker.image(symbol: "circle", side: side, scale: 1, glyph: red, card: blue, rim: .black, gapsGlyph: false))
        let pixels = Pixels(sticker)
        let centre = pixels.glyphCentre()
        let circle = try XCTUnwrap(ListSymbolSticker.leadingInset(symbol: "circle", side: side, scale: 1, glyph: red, card: blue, rim: .black, gapsGlyph: false))
        XCTAssertEqual(pixels[CGPoint(x: circle + 1, y: centre.y)], .black, "the border starts at the inset")
        XCTAssertEqual(pixels[CGPoint(x: circle - 2, y: centre.y)], .clear, "there's ink left of the inset")

        let narrow = try XCTUnwrap(ListSymbolSticker.leadingInset(symbol: "figure.stand", side: side, scale: 1, glyph: red, card: blue, rim: .black, gapsGlyph: false))
        XCTAssertGreaterThan(narrow, circle + 10)
    }

    func testASymbolIsDrawnFromItsFilledVersionWhereThereIsOne() {
        XCTAssertEqual(ListSymbolSticker.drawnName("house"), "house.fill")
        XCTAssertEqual(ListSymbolSticker.drawnName("car.fill"), "car.fill")
        XCTAssertEqual(ListSymbolSticker.drawnName("fork.knife"), "fork.knife", "no fork.knife.fill exists")
    }

    /// Every symbol the picker offers draws from a name SF Symbols has, filled or not.
    func testEverySymbolInThePickerDrawsFromARealSymbol() {
        for symbol in ListSymbolCatalog.all {
            XCTAssertNotNil(UIImage(systemName: ListSymbolSticker.drawnName(symbol.name)), symbol.name)
        }
    }

    func testANameWithNoSymbolDrawsNothing() {
        XCTAssertNil(ListSymbolSticker.image(symbol: "not.a.symbol", side: side, scale: 1, glyph: red, card: blue, rim: .black, gapsGlyph: false))
    }
}

/// A rendered image's pixels, each rounded to the nearest of the few colours a sticker uses.
private struct Pixels {
    enum Ink: Equatable { case red, blue, black, white, clear, other }

    private let width, height: Int
    private let bytes: [UInt8]

    init(_ image: UIImage) {
        let cg = image.cgImage!
        width = cg.width
        height = cg.height
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let context = CGContext(
            data: &bytes, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        context.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))
        self.bytes = bytes
    }

    subscript(_ point: CGPoint) -> Ink {
        let x = Int(point.x), y = Int(point.y)
        guard x >= 0, y >= 0, x < width, y < height else { return .clear }
        let i = (y * width + x) * 4
        let (r, g, b, a) = (bytes[i], bytes[i + 1], bytes[i + 2], bytes[i + 3])
        if a < 40 { return .clear }
        guard a > 215 else { return .other }
        switch (r, g, b) {
        case (200..., ..<55, ..<55): return .red
        case (..<55, ..<55, 200...): return .blue
        case (..<55, ..<55, ..<55): return .black
        case (200..., 200..., 200...): return .white
        default: return .other
        }
    }

    /// The middle of the red pixels: the glyph's centre, in the tests that draw it red.
    func glyphCentre() -> CGPoint {
        var xs: [Int] = [], ys: [Int] = []
        for y in 0 ..< height {
            for x in 0 ..< width where self[CGPoint(x: CGFloat(x), y: CGFloat(y))] == .red {
                xs.append(x)
                ys.append(y)
            }
        }
        return CGPoint(x: CGFloat((xs.min()! + xs.max()!) / 2), y: CGFloat((ys.min()! + ys.max()!) / 2))
    }

    /// The last pixel of `ink` going right from `start` along its row.
    func lastPixel(of ink: Ink, rightFrom start: CGPoint) -> CGPoint {
        var x = Int(start.x)
        while self[CGPoint(x: CGFloat(x + 1), y: start.y)] == ink { x += 1 }
        return CGPoint(x: CGFloat(x), y: start.y)
    }

    /// How many steps along `direction` from `start` until the sticker ends (the first clear pixel).
    func reach(from start: CGPoint, stepping direction: CGPoint) -> Int {
        var steps = 0
        while self[CGPoint(x: start.x + direction.x * CGFloat(steps + 1), y: start.y + direction.y * CGFloat(steps + 1))] != .clear {
            steps += 1
        }
        return steps
    }

    /// The runs of each ink going left from `start` to the image's edge, anti-aliased pixels skipped.
    func widths(leftFrom start: CGPoint) -> [(ink: Ink, width: Int)] {
        var runs: [(ink: Ink, width: Int)] = []
        for x in stride(from: Int(start.x), through: 0, by: -1) {
            let ink = self[CGPoint(x: CGFloat(x), y: start.y)]
            guard ink != .other else { continue }
            if ink == runs.last?.ink { runs[runs.count - 1].width += 1 } else { runs.append((ink, 1)) }
        }
        if runs.last?.ink != .clear { runs.append((.clear, 0)) }
        return runs
    }

    /// The inks met going right from `start` to the image's edge, each run of one ink listed once,
    /// anti-aliased pixels between them skipped.
    func run(rightFrom start: CGPoint) -> [Ink] {
        var inks: [Ink] = []
        for x in Int(start.x) ..< width {
            let ink = self[CGPoint(x: CGFloat(x), y: start.y)]
            if ink != .other, ink != inks.last { inks.append(ink) }
        }
        return inks
    }
}
