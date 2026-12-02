// PROTOTYPE — throwaway, never main. Issue #283.
//
// Question: which card colours, inks, tints and accents should a List have? Four palettes over
// home, a List's screen and the Entry screen's spec sheet, switched by the bar at the bottom or
// `-protoPalette current|tonal|clash|pale`. One seeded List per preset, plus default, dark hex and light hex.
//
//   current — today's presets; every List's name column is Curatr's light yellow
//   tonal   — bright ground, name column a light tint of the same colour, chips in the List's colour
//   clash   — bright ground, name column the paired opposite colour, chips in the List's colour
//   pale    — bright card on home, but the screens' ground is a pale wash and the name column is bright
//
// Main action, selected, Rating and error never change. Ink is black or white, whichever reads, unless
// the owner's font reaches 4.5:1; no text outline except in `current`.

import SwiftUI

enum ProtoScheme: String, CaseIterable {
    case current, tonal, clash, pale
    var label: String {
        switch self {
        case .current: "Current"
        case .tonal: "Tonal"
        case .clash: "Clash"
        case .pale: "Pale ground"
        }
    }
}

@Observable
final class ProtoPalette: @unchecked Sendable {
    static let shared = ProtoPalette()
    var scheme = ProtoScheme(rawValue: UserDefaults.standard.string(forKey: "protoPalette") ?? "") ?? .current
}

/// Every colour one List draws with.
struct ProtoSet {
    let card: ListColor
    let ground: ListColor
    let tint: ListColor
    let accent: ListColor

    /// One bright family, built round Curatr's own yellow, blue and pink; `opposite` is its Clash pair.
    static let brights: [(name: String, hex: String, opposite: String)] = [
        ("red", "#FF7A70", "#5FD9D0"), ("orange", "#FFA64D", "#74B9FF"),
        ("yellow", "#FFDC58", "#B79CFF"), ("green", "#7EDC8B", "#FF90E8"),
        ("teal", "#5FD9D0", "#FF7A70"), ("blue", "#74B9FF", "#FFA64D"),
        ("purple", "#B79CFF", "#FFDC58"), ("pink", "#FF90E8", "#7EDC8B"),
    ]

    static func make(_ scheme: ProtoScheme, card stored: ListColor) -> ProtoSet {
        let cream = ListColor(hex: "#FFF7E8")!
        if stored == .defaultCard {
            let yellow = ListColor(hex: scheme == .current || scheme == .tonal ? "#FFE7A3" : "#FFDC58")!
            return ProtoSet(card: .white, ground: cream, tint: yellow, accent: ListColor(hex: "#74B9FF")!)
        }
        if scheme == .current {
            return ProtoSet(card: stored, ground: stored, tint: ListColor(hex: "#FFE7A3")!, accent: ListColor(hex: "#74B9FF")!)
        }
        let name = ListColor.presets.first { $0.color == stored }?.name
        let bright = brights.first { $0.name == name }
        let card = bright.flatMap { ListColor(hex: $0.hex) } ?? stored
        let opposite = bright.flatMap { ListColor(hex: $0.opposite) }
            ?? (stored == .black ? ListColor(hex: "#FFDC58")! : card.protoOpposite)
        switch scheme {
        case .tonal:
            return ProtoSet(card: card, ground: card, tint: card.protoLighter(0.72), accent: card.protoLighter(0.35))
        case .clash:
            return ProtoSet(card: card, ground: card, tint: opposite, accent: card)
        default:
            return ProtoSet(card: card, ground: card.protoLighter(0.8), tint: card, accent: card.protoLighter(0.5))
        }
    }

    /// Logged at launch, for the issue: the worst contrast each set reaches with its ink.
    static func logContrasts() {
        let cards = ListColor.presets.map { ($0.name, $0.color) }
            + [("navy", ListColor(hex: "#1B2A49")!), ("mint", ListColor(hex: "#DFF5E1")!), ("grey", ListColor(hex: "#777777")!)]
        for scheme in ProtoScheme.allCases where scheme != .current {
            for (name, stored) in cards {
                let set = make(scheme, card: stored)
                let grounds = [set.card, set.ground, set.tint, set.accent]
                let ratios = grounds.map { StatusBarColor.contrast($0.protoInk.luminance, $0.luminance) }
                print("PROTO", scheme.rawValue, name, grounds.map(\.hex).joined(separator: " "), ratios.map { String(format: "%.1f", $0) }.joined(separator: " "))
            }
        }
    }
}

extension ListColor {
    /// Black or white, whichever contrasts more.
    var protoInk: ListColor {
        StatusBarColor.contrast(luminance, 0) >= StatusBarColor.contrast(luminance, 1) ? .black : .white
    }

    func protoInk(preferring font: ListColor) -> ListColor {
        font != .defaultFont && StatusBarColor.contrast(font.luminance, luminance) >= 4.5 ? font : protoInk
    }

    private var rgb: [Double] {
        let value = UInt32(hex.dropFirst(), radix: 16) ?? 0
        return [Double((value >> 16) & 255), Double((value >> 8) & 255), Double(value & 255)]
    }

    func protoLighter(_ amount: Double) -> ListColor {
        let mixed = rgb.map { Int(($0 + (255 - $0) * amount).rounded()) }
        return ListColor(hex: String(format: "#%02X%02X%02X", mixed[0], mixed[1], mixed[2]))!
    }

    /// The hue across the wheel, as bright as the presets.
    var protoOpposite: ListColor {
        var (hue, saturation, brightness, alpha): (CGFloat, CGFloat, CGFloat, CGFloat) = (0, 0, 0, 0)
        UIColor(color).getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
        var (red, green, blue): (CGFloat, CGFloat, CGFloat) = (0, 0, 0)
        let opposite = UIColor(hue: (hue + 0.5).truncatingRemainder(dividingBy: 1), saturation: saturation < 0.05 ? 0 : 0.5, brightness: 1, alpha: 1)
        opposite.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return ListColor(hex: String(format: "#%02X%02X%02X", Int(red * 255), Int(green * 255), Int(blue * 255)))!
    }
}

#if DEBUG
struct ProtoPaletteSwitcher: View {
    private let palette = ProtoPalette.shared

    var body: some View {
        HStack(spacing: 4) {
            arrow("chevron.left", step: -1)
            Text("\(index + 1)/\(ProtoScheme.allCases.count) · \(palette.scheme.label)")
                .font(.system(size: 14, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white)
                .frame(minWidth: 150)
            arrow("chevron.right", step: 1)
        }
        .padding(4)
        .background(Capsule().fill(Color(white: 0.12)))
        .padding(.bottom, 8)
    }

    private var index: Int { ProtoScheme.allCases.firstIndex(of: palette.scheme) ?? 0 }

    private func arrow(_ symbol: String, step: Int) -> some View {
        Button {
            let all = ProtoScheme.allCases
            palette.scheme = all[(index + step + all.count) % all.count]
        } label: {
            Image(systemName: symbol).foregroundStyle(.white).frame(width: 40, height: 40)
        }
    }
}
#endif
