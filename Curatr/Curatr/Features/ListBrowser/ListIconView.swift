import SwiftUI

/// A List's icon, filling whatever frame it's given: the symbol in the List's font colour on its
/// card colour, the photo cropped to fill (fetched as any Photo is, through `PhotoImage`), or —
/// unset, or a photo with no bytes to show — the plain "+" placeholder CONTEXT.md asks for. Shared
/// by the List's own screen, the icon picker and Create/Edit List so a List looks the same in each.
struct ListIconView: View {
    let icon: ListIcon?
    var cardColor: ListColor = .defaultCard
    var fontColor: ListColor = .defaultFont
    var symbolSize: CGFloat = 22

    var body: some View {
        switch icon {
        case let .symbol(name):
            PrototypeListGlyph(
                name: name, box: symbolSize * 1.5,
                card: ListColorPair(card: cardColor, font: fontColor).drawnCard,
                font: ListColorPair(card: cardColor, font: fontColor).drawnFont
            )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(ListColorPair(card: cardColor, font: fontColor).drawnCard)
        case let .photo(photoID):
            PhotoImage(photoID: photoID) { placeholder }
        case .none:
            placeholder
        }
    }

    private var placeholder: some View {
        Image(systemName: "plus")
            .font(.system(size: symbolSize))
            .foregroundStyle(CuratrColor.secondaryText)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(CuratrColor.surface)
    }
}

// MARK: - PROTOTYPE, never merge (#274)

// Which List icon look? Four variants, switched live from the green bar at the bottom:
//   T  Today: plain SF Symbol (control)
//   A  Sticker over SF Symbols (.fill variants)
//   B  Sticker over Phosphor Fill (17 sample subjects)
//   C  Doodle Icons, plain (14 sample subjects)
// The bar's second button flips the List card on home between sticker and plain.
// A subject missing from a sample set shows its SF Symbol faded, so gaps are visible.
// Launch with `-iconLook A` to start on a variant.

@Observable
final class PrototypeIconStore {
    nonisolated(unsafe) static let shared = PrototypeIconStore()
    static let variants: [(id: String, name: String)] = [
        ("T", "Today"), ("A", "Sticker · SF"), ("B", "Sticker · Phosphor"), ("C", "Doodle"),
    ]
    var index: Int = variants.firstIndex { $0.id == UserDefaults.standard.string(forKey: "iconLook") } ?? 1
    var cardSticker = !UserDefaults.standard.bool(forKey: "plainCard")
    var id: String { Self.variants[index].id }

    @MainActor func step(_ by: Int) {
        let count = Self.variants.count
        index = (index + by + count) % count
    }
}

enum PrototypeIconSource {
    static let phosphor: [String: String] = [
        "fork.knife": "fork-knife", "cup.and.saucer": "coffee", "film": "film-slate",
        "gamecontroller": "game-controller", "airplane": "airplane", "house": "house", "book": "book-open",
        "leaf": "leaf", "trophy": "trophy", "heart": "heart", "pawprint": "paw-print",
        "music.note": "music-note", "camera": "camera", "mountain.2": "mountains", "gift": "gift",
        "star": "star", "list.bullet": "list-bullets",
    ]
    static let doodle: Set<String> = [
        "fork.knife", "cup.and.saucer", "film", "airplane", "house", "trophy", "heart", "camera",
        "gift", "star", "list.bullet", "music.note", "birthday.cake", "leaf",
    ]

    /// The SF Symbol to trace: its `.fill` version where one exists.
    static func filled(_ name: String) -> String {
        UIImage(systemName: name + ".fill") != nil ? name + ".fill" : name
    }
}

/// A List's symbol icon, drawn by whichever variant is live. `box` is the square it has to fit in.
struct PrototypeListGlyph: View {
    enum Place { case header, card, picker }
    let name: String
    let box: CGFloat
    let card: Color
    let font: Color
    var place: Place = .header

    private var store: PrototypeIconStore { .shared }

    var body: some View {
        let sticker = store.id == "A" || store.id == "B"
        let wantsSticker = sticker && (place != .card || store.cardSticker)
        Group {
            switch store.id {
            case "A":
                if wantsSticker {
                    PrototypeSticker(size: box / StickerRatio.growth, fill: card, line: font) { s in
                        Image(systemName: PrototypeIconSource.filled(name)).resizable().scaledToFit().frame(width: s, height: s)
                    }
                } else {
                    plainSF(size: box * 0.75)
                }
            case "B":
                if let p = PrototypeIconSource.phosphor[name] {
                    if wantsSticker {
                        PrototypeSticker(size: box / StickerRatio.growth, fill: card, line: font) { s in
                            Image("proto-phosphor-\(p)").renderingMode(.template).resizable().scaledToFit().frame(width: s, height: s)
                        }
                    } else {
                        asset("proto-phosphor-\(p)", size: box * 0.8)
                    }
                } else {
                    plainSF(size: box * 0.6).opacity(0.25)
                }
            case "C":
                if PrototypeIconSource.doodle.contains(name) {
                    asset("proto-doodle-\(name.replacingOccurrences(of: ".", with: "_"))", size: box)
                } else {
                    plainSF(size: box * 0.6).opacity(0.25)
                }
            default:
                plainSF(size: box * 0.75)
            }
        }
        .frame(width: box, height: box)
    }

    private func plainSF(size: CGFloat) -> some View {
        Image(systemName: name).font(.system(size: size)).foregroundStyle(font)
    }

    private func asset(_ asset: String, size: CGFloat) -> some View {
        Image(asset).renderingMode(.template).resizable().scaledToFit()
            .frame(width: size, height: size).foregroundStyle(font)
    }
}

/// The sticker: the glyph solid in the font colour, a thick solid black border hugging it (with a thin
/// card-colour gap only when the glyph is itself dark), and a hard black shadow down and to the right. The pad is
/// a dilation, drawn as copies of the glyph round rings.
struct PrototypeSticker<Glyph: View>: View {
    let size: CGFloat
    let fill: Color
    let line: Color
    @ViewBuilder let glyph: (CGFloat) -> Glyph

    var body: some View {
        let pad = size * StickerRatio.pad
        let lineWidth = max(2.5, size * StickerRatio.line)
        let shadow = max(2, size * StickerRatio.shadow)
        let side = size * StickerRatio.growth + 4
        Canvas { ctx, canvas in
            guard let lineGlyph = ctx.resolveSymbol(id: 0), let fillGlyph = ctx.resolveSymbol(id: 1) else { return }
            let centre = CGPoint(x: canvas.width / 2 - shadow / 2, y: canvas.height / 2 - shadow / 2)
            func dilate(_ glyph: GraphicsContext.ResolvedSymbol, by radius: CGFloat, shift: CGFloat = 0, color: Color) {
                // Copies round rings, then a small blur cut back at half strength, so the edge is smooth.
                ctx.drawLayer { layer in
                    layer.addFilter(.alphaThreshold(min: 0.5, color: color))
                    layer.addFilter(.blur(radius: max(1.2, radius * 0.4)))
                    stamp(glyph, by: radius, shift: shift, into: &layer)
                }
            }
            func stamp(_ glyph: GraphicsContext.ResolvedSymbol, by radius: CGFloat, shift: CGFloat, into ctx: inout GraphicsContext) {
                let rings = max(1, Int((radius / 2).rounded(.up)))
                let steps = max(32, Int(radius * 8))
                ctx.draw(glyph, at: CGPoint(x: centre.x + shift, y: centre.y + shift))
                for ring in 1 ... rings {
                    let r = radius * CGFloat(ring) / CGFloat(rings)
                    for k in 0 ..< steps {
                        let a = CGFloat(k) / CGFloat(steps) * 2 * .pi
                        ctx.draw(glyph, at: CGPoint(x: centre.x + shift + cos(a) * r, y: centre.y + shift + sin(a) * r))
                    }
                }
            }
            // The border hugs the glyph, except a black glyph, which a black border would swallow: that
            // one keeps a thin gap of card colour between the two.
            let gap = Self.isDark(line) ? pad : 0
            dilate(lineGlyph, by: gap + lineWidth, shift: shadow, color: .black)
            dilate(lineGlyph, by: gap + lineWidth, color: .black)
            if gap > 0 { dilate(fillGlyph, by: gap, color: fill) }
            // The glyph itself, solid in the font colour.
            ctx.draw(lineGlyph, at: centre)
        } symbols: {
            glyph(size).foregroundStyle(line).tag(0)
            glyph(size).foregroundStyle(fill).tag(1)
        }
        .frame(width: side, height: side)
        .drawingGroup()
    }

    static func isDark(_ color: Color) -> Bool {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a)
        return 0.2126 * r + 0.7152 * g + 0.0722 * b < 0.25
    }
}

enum StickerRatio {
    /// The card-colour gap between the glyph and its ring.
    static let pad: CGFloat = 0.07
    /// The ring: thick and solid, in the font colour.
    static let line: CGFloat = 0.09
    /// The hard shadow, down and to the right.
    static let shadow: CGFloat = 0.08
    /// How much bigger than the glyph the whole sticker is.
    static var growth: CGFloat { 1 + 2 * (pad + line) + shadow }
}

/// #275's dotted band, for judging the sticker against it.
struct PrototypeDottedBand: View {
    let card: Color
    let font: Color

    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(card))
            let step: CGFloat = 10, dot: CGFloat = 3.5
            var y: CGFloat = step / 2
            while y < size.height {
                var x: CGFloat = step / 2
                while x < size.width {
                    ctx.fill(Path(ellipseIn: CGRect(x: x - dot / 2, y: y - dot / 2, width: dot, height: dot)), with: .color(font.opacity(0.5)))
                    x += step
                }
                y += step
            }
        }
    }
}

private struct PrototypeIconSwitcher: View {
    private let store = PrototypeIconStore.shared

    var body: some View {
        HStack(spacing: 8) {
            Button { store.step(-1) } label: { Image(systemName: "chevron.left").frame(width: 28, height: 30) }
            Text("\(store.id): \(PrototypeIconStore.variants[store.index].name)")
                .font(.system(size: 13, weight: .bold))
                .frame(maxWidth: .infinity)
            Button { store.step(1) } label: { Image(systemName: "chevron.right").frame(width: 28, height: 30) }
            Button { store.cardSticker.toggle() } label: {
                Text(store.cardSticker ? "Card: sticker" : "Card: plain").font(.system(size: 11, weight: .semibold))
                    .padding(.horizontal, 8).frame(height: 26).background(Color.white.opacity(0.6)).clipShape(Capsule())
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.black)
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.green)
        .clipShape(Capsule())
    }
}

enum PrototypeIconSwitcherWindow {
    @MainActor private static var window: UIWindow?

    @MainActor static func install() {
        guard window == nil,
              let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first
        else { return }
        let bounds = scene.screen.bounds
        let size = CGSize(width: 320, height: 34)
        let bar = UIWindow(windowScene: scene)
        bar.frame = CGRect(x: (bounds.width - size.width) / 2, y: bounds.height - size.height - 2, width: size.width, height: size.height)
        bar.windowLevel = .alert + 1
        bar.backgroundColor = .clear
        let host = UIHostingController(rootView: PrototypeIconSwitcher())
        host.view.backgroundColor = .clear
        host.safeAreaRegions = []
        bar.rootViewController = host
        bar.isHidden = false
        window = bar
    }
}

// PROTOTYPE (#274): a page showing how the sticker is built, step by step. Launch with -howItsBuilt YES.
private let protoTeal = Color(red: 0x5C/255, green: 0xCC/255, blue: 0xCC/255)
private let protoBlue = Color(red: 0x5C/255, green: 0x78/255, blue: 0xCC/255)

struct ProtoLayers: OptionSet { let rawValue: Int
  static let shadow = ProtoLayers(rawValue: 1), border = ProtoLayers(rawValue: 2), gap = ProtoLayers(rawValue: 4), glyph = ProtoLayers(rawValue: 8) }

struct ProtoStepSticker: View {
  var name = "fork.knife"
  var glyphColor: Color
  var card: Color
  var layers: ProtoLayers
  var gap: CGFloat = 0
  func glyph(_ c: Color) -> some View { Image(systemName: PrototypeIconSource.filled(name)).resizable().scaledToFit().frame(width: 70, height: 70).foregroundStyle(c) }
  func offsets(_ r: CGFloat) -> [CGSize] {
    var o: [CGSize] = [.zero]
    for ring in stride(from: r/3, through: r, by: r/3) { for k in 0..<48 { let a = Double(k)/48 * 2 * .pi; o.append(CGSize(width: cos(a)*ring, height: sin(a)*ring)) } }
    return o
  }
  func fat(_ c: Color, _ r: CGFloat) -> some View {
    ZStack { ForEach(Array(offsets(r).enumerated()), id: \.offset) { _, d in glyph(c).offset(d) } }
  }
  var body: some View {
    let ring: CGFloat = 7, shadow: CGFloat = 7
    ZStack {
      if layers.contains(.shadow) { fat(.black, gap + ring).offset(x: shadow, y: shadow) }
      if layers.contains(.border) { fat(.black, gap + ring) }
      if layers.contains(.gap) && gap > 0 { fat(card, gap) }
      if layers.contains(.glyph) { glyph(glyphColor) }
    }
    .offset(x: -3, y: -3)
    .frame(width: 130, height: 130)
  }
}

struct ProtoTile<V: View>: View {
  let title: String; let card: Color; @ViewBuilder let v: V
  var body: some View {
    VStack(spacing: 6) {
      v.frame(width: 150, height: 150).background(card).overlay(Rectangle().stroke(.black, lineWidth: 2))
      Text(title).font(.system(size: 19, weight: .semibold)).multilineTextAlignment(.center).frame(width: 156, height: 52, alignment: .top)
    }
  }
}

struct ProtoArrow: View { var body: some View { Text("→").font(.system(size: 22, weight: .bold)).frame(height: 150) } }

struct PrototypeHowItsBuilt: View {
  var body: some View {
    VStack(alignment: .leading, spacing: 18) {
      Text("1  How it's built: white glyph on blue").font(.system(size: 26, weight: .bold))
      HStack(alignment: .top, spacing: 2) {
        ProtoTile(title: "① The SF Symbol,\nin the font colour", card: protoBlue) { ProtoStepSticker(glyphColor: .white, card: protoBlue, layers: [.glyph]) }
        ProtoArrow()
        ProtoTile(title: "② A fattened copy,\nin black", card: protoBlue) { ProtoStepSticker(glyphColor: .white, card: protoBlue, layers: [.border]) }
        ProtoArrow()
        ProtoTile(title: "③ Another, shifted\ndown-right: the shadow", card: protoBlue) { ProtoStepSticker(glyphColor: .white, card: protoBlue, layers: [.shadow, .border]) }
        ProtoArrow()
        ProtoTile(title: "④ The symbol on top:\nblack border + shadow", card: protoBlue) { ProtoStepSticker(glyphColor: .white, card: protoBlue, layers: [.shadow, .border, .glyph]) }
      }
      Text("2  Same steps, black glyph on teal").font(.system(size: 26, weight: .bold))
      HStack(alignment: .top, spacing: 2) {
        ProtoTile(title: "① The SF Symbol,\nin black", card: protoTeal) { ProtoStepSticker(glyphColor: .black, card: protoTeal, layers: [.glyph]) }
        ProtoArrow()
        ProtoTile(title: "② A fattened copy,\nin black", card: protoTeal) { ProtoStepSticker(glyphColor: .black, card: protoTeal, layers: [.border]) }
        ProtoArrow()
        ProtoTile(title: "③ + the shadow", card: protoTeal) { ProtoStepSticker(glyphColor: .black, card: protoTeal, layers: [.shadow, .border]) }
        ProtoArrow()
        ProtoTile(title: "④ Black on black:\nno border, just a blob", card: protoTeal) { ProtoStepSticker(glyphColor: .black, card: protoTeal, layers: [.shadow, .border, .glyph]) }
      }
      Text("3  The options for a black glyph").font(.system(size: 26, weight: .bold))
      HStack(alignment: .top, spacing: 26) {
        ProtoTile(title: "(a) Accept it:\njust bolder + shadow", card: protoTeal) { ProtoStepSticker(glyphColor: .black, card: protoTeal, layers: [.shadow, .border, .glyph]) }
        ProtoTile(title: "(b) A card-colour gap\nbetween glyph and border", card: protoTeal) { ProtoStepSticker(glyphColor: .black, card: protoTeal, layers: [.shadow, .border, .gap, .glyph], gap: 4) }
        ProtoTile(title: "(c) Always a white glyph\nwith a black border", card: protoTeal) { ProtoStepSticker(glyphColor: .white, card: protoTeal, layers: [.shadow, .border, .glyph]) }
      }
    }
    .padding(24).background(Color(red: 1, green: 0.97, blue: 0.91)).foregroundStyle(.black)
  }
}


enum PrototypeHowItsBuiltExport {
    /// Renders the page to Documents/how-the-sticker-is-built.png, for pulling off the Simulator.
    @MainActor static func run() {
        guard UserDefaults.standard.bool(forKey: "howItsBuilt") else { return }
        let renderer = ImageRenderer(content: PrototypeHowItsBuilt())
        renderer.scale = 2
        guard let data = renderer.uiImage?.pngData(),
              let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        try? data.write(to: dir.appendingPathComponent("how-the-sticker-is-built.png"))
    }
}
