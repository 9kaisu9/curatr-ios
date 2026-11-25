import UIKit
import XCTest
@testable import Curatr

/// A List's symbol drawn as a sticker (#274): the glyph in the font colour, a solid black border
/// hugging it, and a black shadow down and to the right — read back pixel by pixel from a filled
/// circle, whose edge is easy to find.
final class ListSymbolStickerTests: XCTestCase {
    private let side: CGFloat = 120
    private let red = UIColor(red: 1, green: 0, blue: 0, alpha: 1)
    private let blue = UIColor(red: 0, green: 0, blue: 1, alpha: 1)

    func testTheGlyphIsInTheFontColourWithABlackBorderHuggingIt() throws {
        let sticker = try XCTUnwrap(ListSymbolSticker.image(symbol: "circle", side: side, scale: 1, glyph: red, card: blue, gapsGlyph: false))
        let pixels = Pixels(sticker)
        let centre = pixels.glyphCentre(of: red)

        XCTAssertEqual(pixels[centre], .red)
        let edge = pixels.lastPixel(of: .red, rightFrom: centre)
        // One anti-aliased pixel where glyph and border meet, then black.
        XCTAssertEqual(pixels[CGPoint(x: edge.x + 2, y: edge.y)], .black, "the border starts right at the glyph's edge")
        let border = ListSymbolSticker.Metrics(side: side).border
        XCTAssertEqual(pixels[CGPoint(x: edge.x + border - 1, y: edge.y)], .black, "the border is solid all the way across")
    }

    func testTheShadowFallsDownAndToTheRightOnly() throws {
        let sticker = try XCTUnwrap(ListSymbolSticker.image(symbol: "circle", side: side, scale: 1, glyph: red, card: blue, gapsGlyph: false))
        let pixels = Pixels(sticker)
        let centre = pixels.glyphCentre(of: red)

        let downRight = pixels.reach(from: centre, stepping: CGPoint(x: 1, y: 1))
        let upLeft = pixels.reach(from: centre, stepping: CGPoint(x: -1, y: -1))
        let shadow = ListSymbolSticker.Metrics(side: side).shadow
        XCTAssertGreaterThanOrEqual(downRight - upLeft, Int(shadow) - 2, "the shadow adds its offset down and to the right")
        let downLeft = pixels.reach(from: centre, stepping: CGPoint(x: -1, y: 1))
        let upRight = pixels.reach(from: centre, stepping: CGPoint(x: 1, y: -1))
        XCTAssertLessThanOrEqual(abs(downLeft - upLeft), 2, "nothing extra up or to the left")
        XCTAssertLessThanOrEqual(abs(upRight - upLeft), 2, "nothing extra up or to the left")
    }

    /// A black glyph against its black border would be one blob: a gap of card colour parts them.
    func testADarkGlyphKeepsAGapOfCardColourFromItsBorder() throws {
        let sticker = try XCTUnwrap(ListSymbolSticker.image(symbol: "circle", side: side, scale: 1, glyph: .black, card: blue, gapsGlyph: true))
        let pixels = Pixels(sticker)
        let centre = CGPoint(x: sticker.size.width / 2 - ListSymbolSticker.Metrics(side: side).shadow / 2, y: sticker.size.height / 2 - ListSymbolSticker.Metrics(side: side).shadow / 2)

        let row = pixels.run(rightFrom: centre)
        XCTAssertEqual(row, [.black, .blue, .black, .clear], "glyph, gap, border, then nothing")
    }

    func testAGlyphThatShowsAgainstBlackHasNoGap() throws {
        let sticker = try XCTUnwrap(ListSymbolSticker.image(symbol: "circle", side: side, scale: 1, glyph: red, card: blue, gapsGlyph: false))
        let pixels = Pixels(sticker)

        XCTAssertEqual(pixels.run(rightFrom: pixels.glyphCentre(of: red)), [.red, .black, .clear])
    }

    func testASymbolIsDrawnFromItsFilledVersionWhereThereIsOne() {
        XCTAssertEqual(ListSymbolSticker.drawnName("house"), "house.fill")
        XCTAssertEqual(ListSymbolSticker.drawnName("car.fill"), "car.fill")
        XCTAssertEqual(ListSymbolSticker.drawnName("fork.knife"), "fork.knife", "no fork.knife.fill exists")
    }

    func testANameWithNoSymbolDrawsNothing() {
        XCTAssertNil(ListSymbolSticker.image(symbol: "not.a.symbol", side: side, scale: 1, glyph: red, card: blue, gapsGlyph: false))
    }
}

/// A rendered image's pixels, each rounded to the nearest of the few colours a sticker uses.
private struct Pixels {
    enum Ink: Equatable { case red, blue, black, clear, other }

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
        default: return .other
        }
    }

    /// The middle of the pixels in `ink`'s colour: the glyph's centre.
    func glyphCentre(of _: UIColor) -> CGPoint {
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

    /// The last pixel of `ink` going from `start` along `direction` (a unit step in x and y).
    func lastPixel(of ink: Ink, from start: CGPoint, stepping direction: CGPoint) -> CGPoint {
        var point = start
        while self[CGPoint(x: point.x + direction.x, y: point.y + direction.y)] == ink {
            point = CGPoint(x: point.x + direction.x, y: point.y + direction.y)
        }
        return point
    }

    /// How many steps along `direction` from `start` until the sticker ends (the first clear pixel).
    func reach(from start: CGPoint, stepping direction: CGPoint) -> Int {
        var steps = 0
        while self[CGPoint(x: start.x + direction.x * CGFloat(steps + 1), y: start.y + direction.y * CGFloat(steps + 1))] != .clear {
            steps += 1
        }
        return steps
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
