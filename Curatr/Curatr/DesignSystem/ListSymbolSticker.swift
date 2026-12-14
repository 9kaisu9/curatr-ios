import CoreImage
import CoreImage.CIFilterBuiltins
import SwiftUI
import UIKit

/// A List's symbol icon drawn as a sticker (#274), lifted off its card: the glyph solid in the
/// List's second colour, or else its ink, a solid border hugging its shape, and under it a solid
/// extrusion in the same colour reaching down and to the right, so the sticker looks pulled up off
/// the card. That rim is black, or white on a dark card (`ListPalette.stickerRim`, #289). A glyph
/// that would vanish into it (`ListPalette.gapsGlyph`) drops the border: a halo of card colour sets
/// it off from its extrusion instead, which shows past the halo as a thin rim, like a die-cut edge.
///
/// SF Symbols are images, not paths, so the border can't be a stroke: it's the glyph's silhouette
/// grown outwards by a circle (Core Image's morphology filter), which hugs every part of the glyph,
/// thin or separate ones too. Drawn once per symbol, size and colours, rim's included, then kept (`cache`).
enum ListSymbolSticker {
    /// How a sticker of `side` points shares its square: the border or halo around the glyph, the
    /// extrusion's depth, and what's left for the glyph itself.
    struct Metrics {
        let side: CGFloat

        /// The border's width, in points.
        var border: CGFloat { max(2, side * 0.055) }
        /// The halo of card colour round a dark glyph, in points. Narrower than the border, so the
        /// extrusion's rim shows past it. Kept clear for every glyph, so a symbol is the same size
        /// whatever its colours.
        var gap: CGFloat { max(1.5, side * 0.04) }
        /// How far the extrusion reaches down and to the right, in points.
        var depth: CGFloat { max(2.5, side * 0.07) }

        /// The square the glyph is fitted into, inside the gap and border, clear of the extrusion.
        var glyphRect: CGRect {
            let margin = border + gap
            let glyphSide = side - 2 * margin - depth
            return CGRect(x: margin, y: margin, width: glyphSide, height: glyphSide)
        }
    }

    /// The name drawn for a stored `symbol`: its filled version where there is one, since a solid
    /// shape makes a cleaner sticker than an outline (`house` draws as `house.fill`).
    static func drawnName(_ symbol: String) -> String {
        guard !symbol.hasSuffix(".fill") else { return symbol }
        let filled = symbol + ".fill"
        return UIImage(systemName: filled) == nil ? symbol : filled
    }

    /// The sticker for `symbol` in a `side`-point square at `scale` pixels a point, or `nil` for a
    /// name with no SF Symbol.
    static func image(symbol: String, side: CGFloat, scale: CGFloat, glyph: UIColor, card: UIColor, rim: UIColor, gapsGlyph: Bool) -> UIImage? {
        let key = "\(symbol)|\(side)|\(scale)|\(rgba(glyph))|\(rgba(card))|\(rgba(rim))|\(gapsGlyph)" as NSString
        if let cached = cache.object(forKey: key) { return cached }
        guard let image = render(symbol: symbol, metrics: Metrics(side: side), scale: scale, glyph: glyph, card: card, rim: rim, gapsGlyph: gapsGlyph) else {
            return nil
        }
        cache.setObject(image, forKey: key)
        return image
    }

    private static let cache = NSCache<NSString, UIImage>()

    /// How far in from its square's left edge the sticker's ink starts, in points: past the glyph's
    /// own fitting, its border or halo. Lets a sticker line up with text beside or below it. `nil`
    /// where `image` is.
    static func leadingInset(symbol: String, side: CGFloat, scale: CGFloat, glyph: UIColor, card: UIColor, rim: UIColor, gapsGlyph: Bool) -> CGFloat? {
        let key = "\(symbol)|\(side)|\(scale)|\(gapsGlyph)" as NSString
        if let cached = insetCache.object(forKey: key) { return CGFloat(cached.doubleValue) }
        guard let image = image(symbol: symbol, side: side, scale: scale, glyph: glyph, card: card, rim: rim, gapsGlyph: gapsGlyph),
              let inset = firstInkedColumn(of: image) else { return nil }
        insetCache.setObject(NSNumber(value: Double(inset)), forKey: key)
        return inset
    }

    /// Keyed without colours: the ink's shape is the same whatever they are.
    private static let insetCache = NSCache<NSString, NSNumber>()

    /// The leftmost column holding any ink, in points.
    private static func firstInkedColumn(of image: UIImage) -> CGFloat? {
        guard let cgImage = image.cgImage else { return nil }
        let (width, height) = (cgImage.width, cgImage.height)
        var alpha = [UInt8](repeating: 0, count: width * height)
        guard let context = CGContext(
            data: &alpha, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width,
            space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue
        ) else { return nil }
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        for column in 0..<width where (0..<height).contains(where: { alpha[$0 * width + column] > 127 }) {
            return CGFloat(column) / image.scale
        }
        return nil
    }

    private static func rgba(_ color: UIColor) -> String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        return "\(r),\(g),\(b),\(a)"
    }
    private static let context = CIContext(options: [.cacheIntermediates: false])

    private static func render(symbol: String, metrics: Metrics, scale: CGFloat, glyph: UIColor, card: UIColor, rim: UIColor, gapsGlyph: Bool) -> UIImage? {
        guard let silhouette = silhouette(of: drawnName(symbol), metrics: metrics, scale: scale) else { return nil }
        let pixels = { (points: CGFloat) in points * scale }
        let canvas = CGRect(x: 0, y: 0, width: pixels(metrics.side), height: pixels(metrics.side))

        let outline = grown(silhouette, by: pixels(metrics.border))
        var sticker = filled(extruded(outline, by: pixels(metrics.depth)), with: rim)
        if gapsGlyph {
            sticker = filled(grown(silhouette, by: pixels(metrics.gap)), with: card).composited(over: sticker)
        }
        sticker = filled(silhouette, with: glyph).composited(over: sticker)

        guard let cgImage = context.createCGImage(sticker.cropped(to: canvas), from: canvas) else { return nil }
        return UIImage(cgImage: cgImage, scale: scale, orientation: .up)
    }

    /// The glyph, white on clear, fitted to the middle of `metrics.glyphRect`.
    private static func silhouette(of name: String, metrics: Metrics, scale: CGFloat) -> CIImage? {
        let rect = metrics.glyphRect
        guard let symbol = UIImage(systemName: name, withConfiguration: UIImage.SymbolConfiguration(pointSize: rect.height))?
            .withTintColor(.white, renderingMode: .alwaysOriginal)
        else { return nil }
        let fit = min(rect.width / symbol.size.width, rect.height / symbol.size.height)
        let size = CGSize(width: symbol.size.width * fit, height: symbol.size.height * fit)
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = false
        let drawn = UIGraphicsImageRenderer(size: CGSize(width: metrics.side, height: metrics.side), format: format).image { _ in
            symbol.draw(in: CGRect(x: rect.midX - size.width / 2, y: rect.midY - size.height / 2, width: size.width, height: size.height))
        }
        return drawn.cgImage.map { CIImage(cgImage: $0) }
    }

    /// `image`'s shape grown outwards by `radius` pixels in every direction.
    private static func grown(_ image: CIImage, by radius: CGFloat) -> CIImage {
        let filter = CIFilter.morphologyMaximum()
        filter.inputImage = image
        filter.radius = Float(radius)
        return filter.outputImage ?? image
    }

    /// `shape` with its sides run solid `depth` pixels down and to the right, as if pulled up off the
    /// page. Each pass doubles how far it reaches, so a deep extrusion takes a handful of steps.
    private static func extruded(_ shape: CIImage, by depth: CGFloat) -> CIImage {
        var extrusion = shape
        var reached: CGFloat = 0
        while reached < depth {
            let step = min(reached + 1, depth - reached)
            // Core Image counts y upwards: down the screen is negative.
            extrusion = extrusion.transformed(by: CGAffineTransform(translationX: step, y: -step)).composited(over: extrusion)
            reached += step
        }
        return extrusion
    }

    /// `shape`'s silhouette, solid in `color`.
    private static func filled(_ shape: CIImage, with color: UIColor) -> CIImage {
        CIImage(color: CIColor(color: color))
            .cropped(to: shape.extent)
            .applyingFilter("CIBlendWithAlphaMask", parameters: [
                kCIInputBackgroundImageKey: CIImage.empty(),
                kCIInputMaskImageKey: shape,
            ])
    }
}

/// A List's symbol as a sticker (`ListSymbolSticker`) in a `side`-point square, in the List's
/// colours: its glyph in the second colour, or else the ink (`ListPalette.glyph`), on its rim
/// (`ListPalette.stickerRim`). A glyph that wouldn't show against the rim keeps a gap from it.
struct ListSymbolStickerView: View {
    let symbol: String
    let palette: ListPalette
    let side: CGFloat
    /// Shifts the sticker left so its ink, not its square, starts at its leading edge: for a sticker
    /// above text that should line up with it.
    var alignsInk = false

    @Environment(\.displayScale) private var displayScale

    var body: some View {
        Group {
            if let image = ListSymbolSticker.image(
                symbol: symbol,
                side: side,
                scale: displayScale,
                glyph: UIColor(palette.glyph.color),
                card: UIColor(palette.card.color),
                rim: UIColor(palette.stickerRim.color),
                gapsGlyph: palette.gapsGlyph
            ) {
                Image(uiImage: image)
            } else {
                Color.clear
            }
        }
        .frame(width: side, height: side)
        .offset(x: alignsInk ? -inkInset : 0)
        .accessibilityElement()
        .accessibilityLabel(label)
    }

    /// How far in the ink starts (`ListSymbolSticker.leadingInset`).
    private var inkInset: CGFloat {
        ListSymbolSticker.leadingInset(
            symbol: symbol, side: side, scale: displayScale,
            glyph: UIColor(palette.glyph.color), card: UIColor(palette.card.color),
            rim: UIColor(palette.stickerRim.color), gapsGlyph: palette.gapsGlyph
        ) ?? 0
    }

    /// What the symbol shows, in plain words: its name in the picker, or the bare symbol name for
    /// one the picker doesn't offer.
    private var label: String { ListSymbolCatalog.label(for: symbol) }
}
