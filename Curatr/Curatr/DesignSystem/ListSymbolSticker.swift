import CoreImage
import CoreImage.CIFilterBuiltins
import UIKit

/// A List's symbol icon drawn as a sticker (#274): the glyph solid in the List's font colour, a
/// solid black border hugging its shape, and a hard black shadow down and to the right. A glyph
/// dark enough to vanish into that black (`gapsGlyph`) keeps a thin gap of card colour between it
/// and the border, or the two would merge into one blob.
///
/// SF Symbols are images, not paths, so the border can't be a stroke: it's the glyph's silhouette
/// grown outwards by a circle (Core Image's morphology filter), which hugs every part of the glyph,
/// thin or separate ones too. Drawn once per symbol, size and colours, then kept (`cache`).
enum ListSymbolSticker {
    /// How a sticker of `side` points shares its square: the border and gap around the glyph, the
    /// shadow's offset, and what's left for the glyph itself.
    struct Metrics {
        let side: CGFloat

        /// The border's width, in points.
        var border: CGFloat { max(2, side * 0.055) }
        /// The card-colour gap a dark glyph keeps from its border, in points. Kept clear for every
        /// glyph, so a symbol is the same size whatever its colours.
        var gap: CGFloat { max(1.5, side * 0.04) }
        /// How far the shadow sits down and to the right, in points.
        var shadow: CGFloat { max(2, side * 0.06) }

        /// The square the glyph is fitted into, inside the gap and border, clear of the shadow.
        var glyphRect: CGRect {
            let margin = border + gap
            let glyphSide = side - 2 * margin - shadow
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
    static func image(symbol: String, side: CGFloat, scale: CGFloat, glyph: UIColor, card: UIColor, gapsGlyph: Bool) -> UIImage? {
        let key = "\(symbol)|\(side)|\(scale)|\(rgba(glyph))|\(rgba(card))|\(gapsGlyph)" as NSString
        if let cached = cache.object(forKey: key) { return cached }
        guard let image = render(symbol: symbol, metrics: Metrics(side: side), scale: scale, glyph: glyph, card: card, gapsGlyph: gapsGlyph) else {
            return nil
        }
        cache.setObject(image, forKey: key)
        return image
    }

    private static let cache = NSCache<NSString, UIImage>()

    private static func rgba(_ color: UIColor) -> String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        return "\(r),\(g),\(b),\(a)"
    }
    private static let context = CIContext(options: [.cacheIntermediates: false])

    private static func render(symbol: String, metrics: Metrics, scale: CGFloat, glyph: UIColor, card: UIColor, gapsGlyph: Bool) -> UIImage? {
        guard let silhouette = silhouette(of: drawnName(symbol), metrics: metrics, scale: scale) else { return nil }
        let pixels = { (points: CGFloat) in points * scale }
        let canvas = CGRect(x: 0, y: 0, width: pixels(metrics.side), height: pixels(metrics.side))

        let outline = grown(silhouette, by: pixels(metrics.border + (gapsGlyph ? metrics.gap : 0)))
        let shadow = filled(outline, with: .black)
            // Core Image counts y upwards: down the screen is negative.
            .transformed(by: CGAffineTransform(translationX: pixels(metrics.shadow), y: -pixels(metrics.shadow)))
        var sticker = filled(outline, with: .black).composited(over: shadow)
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

import SwiftUI

/// A List's symbol as a sticker (`ListSymbolSticker`) in a `side`-point square, in the List's
/// colours. Its glyph keeps a gap from the border when the font colour is too dark for the black
/// to show against it: the same line `CuratrPage.outlinesText` draws for a List's text.
struct ListSymbolStickerView: View {
    let symbol: String
    let colorPair: ListColorPair
    let side: CGFloat

    @Environment(\.displayScale) private var displayScale

    var body: some View {
        Group {
            if let image = ListSymbolSticker.image(
                symbol: symbol,
                side: side,
                scale: displayScale,
                glyph: UIColor(colorPair.drawnFont),
                card: UIColor(colorPair.drawnCard),
                gapsGlyph: !colorPair.page.outlinesText
            ) {
                Image(uiImage: image)
            } else {
                Color.clear
            }
        }
        .frame(width: side, height: side)
        .accessibilityElement()
        .accessibilityLabel(label)
    }

    /// What the symbol shows, in plain words: its name in the picker, or the bare symbol name for
    /// one the picker doesn't offer.
    private var label: String {
        ListSymbolCatalog.canonical(symbol)
            .flatMap { name in ListSymbolCatalog.all.first { $0.name == name }?.label } ?? symbol
    }
}
