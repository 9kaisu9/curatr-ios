import SwiftUI

/// Curatr's icon button: a 40pt bordered circle holding one SF Symbol — the × that closes a sheet,
/// the chevron that goes back, a nav bar's trailing actions. Every icon-only control in Curatr's own
/// chrome is this one shape (ADR-0012), never a native toolbar item or glass button.
///
/// Its colour follows the same rule as `CuratrPillButton` (ADR-0013): white by default; `filled`
/// (black, white icon) for the one main action on a screen, e.g. the + that adds a List or an
/// Entry; `isOn` (the darker beige) while what it controls is switched on. `iconRotation` turns
/// the symbol alone, for a map's compass pointing to north. `accessibilityLabel` is required,
/// since an icon alone says nothing to VoiceOver.
struct CuratrIconButton: View {
    let systemImage: String
    let accessibilityLabel: String
    var filled: Bool = false
    var isOn: Bool = false
    var iconRotation: Angle = .zero
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            CuratrIconCircle(systemImage: systemImage, filled: filled, isOn: isOn, iconRotation: iconRotation)
                .opacity(isEnabled ? 1 : 0.4)
        }
        .buttonStyle(.curatr)
        .accessibilityLabel(accessibilityLabel)
    }
}

/// The circle `CuratrIconButton` draws, on its own for a control that brings its own tap handling —
/// a `NavigationLink`, or a `Menu`'s label.
struct CuratrIconCircle: View {
    let systemImage: String
    var filled: Bool = false
    var isOn: Bool = false
    var iconRotation: Angle = .zero

    static let diameter: CGFloat = 40

    // PROTOTYPE (#231): the filled + takes the switcher's candidate colour.
    @AppStorage(AddColorCandidate.storageKey) private var candidate: AddColorCandidate = .today
    @AppStorage(AddColorCandidate.borderKey) private var showsBorder = false

    var body: some View {
        Image(systemName: systemImage)
            .rotationEffect(iconRotation)
            .foregroundStyle(filled ? candidate.glyph : CuratrColor.black)
            .frame(width: Self.diameter, height: Self.diameter)
            .background(background)
            .overlay(Circle().stroke(filled && candidate != .today && !showsBorder ? .clear : CuratrColor.border, lineWidth: 1))
            .clipShape(Circle())
            .contentShape(Circle())
    }

    private var background: Color {
        if filled { return candidate.color }
        return isOn ? CuratrColor.primaryActive : CuratrColor.white
    }
}

// PROTOTYPE — throwaway, lives only on kaisu/231-add-colour-prototype. Never merge.
//
// Question (#231): which colour should the Add buttons (New List on home, Add Entry on a List)
// take instead of black? Every candidate is ≥3:1 against the ground and both beiges, and carries a
// white + at ≥3:1 (checked in triage). The switcher's own black pill doubles as the dark-mode check.
enum AddColorCandidate: String, CaseIterable {
    case today, onBeige, sand, camel, tan, latte, teal, forest, ink, indigo, plum

    var hex: UInt32 {
        switch self {
        case .today: 0x000000
        case .onBeige: 0xDCD0B9
        case .sand: 0xD8C29A
        case .camel: 0xC9A66E
        case .tan: 0xB0936A
        case .latte: 0x9C7F5C
        case .teal: 0x2E7D78
        case .forest: 0x3F7A4E
        case .ink: 0x3557A6
        case .indigo: 0x5146B0
        case .plum: 0x7B3F6E
        }
    }

    var color: Color { Color(hex: hex) }

    /// Round 2: a beige can't carry a white + (under 3:1), so the beiges take a black one.
    var isBeige: Bool { [.onBeige, .sand, .camel, .tan, .latte].contains(self) }
    var glyph: Color { isBeige ? .black : .white }

    var label: String {
        switch self {
        case .today: "Black (today)"
        case .onBeige: "On-beige (ref) #DCD0B9"
        default: "\(rawValue.capitalized) #\(String(format: "%06X", hex))"
        }
    }

    static let storageKey = "prototype.addColor"
    static let borderKey = "prototype.addBorder"
}

#if DEBUG
/// The floating switcher: ‹ candidate › ring — high-contrast and plainly not part of the design.
struct AddColorPrototypeSwitcher: View {
    @AppStorage(AddColorCandidate.storageKey) private var candidate: AddColorCandidate = .today
    @AppStorage(AddColorCandidate.borderKey) private var showsBorder = false

    var body: some View {
        HStack(spacing: CuratrSpacing.xs) {
            Button { candidate = step(-1) } label: { Image(systemName: "chevron.left").frame(width: 32, height: 32) }
            Text(candidate.label)
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .frame(minWidth: 150)
            Button { candidate = step(1) } label: { Image(systemName: "chevron.right").frame(width: 32, height: 32) }
            Divider().frame(height: 20).overlay(.yellow.opacity(0.4))
            // The candidate on black: a glance at how it holds up on a dark ground.
            Image(systemName: "plus")
                .foregroundStyle(candidate.glyph)
                .frame(width: 28, height: 28)
                .background(Circle().fill(candidate.color))
            Button { showsBorder.toggle() } label: {
                Text("ring")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 4)
                    .foregroundStyle(showsBorder ? .black : .yellow)
                    .background(Capsule().fill(showsBorder ? .yellow : .clear))
            }
        }
        .foregroundStyle(.yellow)
        .padding(.horizontal, CuratrSpacing.small)
        .padding(.vertical, CuratrSpacing.xs)
        .background(Capsule().fill(.black))
        .shadow(color: .black.opacity(0.3), radius: 8, y: 2)
        .accessibilityIdentifier("addColorPrototypeSwitcher")
    }

    private func step(_ by: Int) -> AddColorCandidate {
        let all = AddColorCandidate.allCases
        return all[(all.firstIndex(of: candidate)! + by + all.count) % all.count]
    }
}
#endif

#Preview {
    HStack(spacing: CuratrSpacing.medium) {
        CuratrIconButton(systemImage: "chevron.left", accessibilityLabel: "Back") {}
        CuratrIconButton(systemImage: "xmark", accessibilityLabel: "Close") {}
        CuratrIconButton(systemImage: "line.3.horizontal.decrease", accessibilityLabel: "Sort and Filter", isOn: true) {}
        CuratrIconButton(systemImage: "plus", accessibilityLabel: "New List", filled: true) {}
        CuratrIconButton(systemImage: "ellipsis", accessibilityLabel: "More") {}
            .disabled(true)
    }
    .padding()
    .background(CuratrColor.background)
}
