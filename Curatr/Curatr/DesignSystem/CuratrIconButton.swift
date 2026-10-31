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

    // PROTOTYPE (#231): the filled + takes the switcher's look.
    @AppStorage(AddColorLook.storageKey) private var look: AddColorLook = .today
    @AppStorage(AddColorLook.borderKey) private var showsBorder = false

    var body: some View {
        Image(systemName: systemImage)
            .rotationEffect(iconRotation)
            .foregroundStyle(filled ? look.plusGlyph : CuratrColor.black)
            .frame(width: Self.diameter, height: Self.diameter)
            .background(background)
            .overlay(Circle().stroke(filled && look != .today && look != .plain && !showsBorder ? .clear : CuratrColor.border, lineWidth: 1))
            .clipShape(Circle())
            .contentShape(Circle())
    }

    private var background: Color {
        if filled { return look.plusFill }
        return isOn ? CuratrColor.primaryActive : CuratrColor.white
    }
}

// PROTOTYPE — throwaway, lives only on kaisu/231-add-colour-prototype. Never merge.
//
// Question (#231): what should stand out instead of black? Round 1 tried dark accents on the +
// alone (teal…plum, white +); round 2 beiges with a black + (a50f68d). Round 3 widens the scope:
// an orange on the + alone, or on every main action (filled pills, the dialog's primary, Voice
// Entry's record button, View My Profile) — and, where that orange is the Rating's own amber, the
// Rating pills darkened to keep them apart. Every orange carries black text: white on them is <2:1.
enum AddColorLook: String, CaseIterable {
    case today, plusLight, allLight, allAmber, allAmberDarkRating, allAmberDeepRating, plusDark, allDark, greyWhite, greyBlack, satWhite, satBlack, plain

    static let lightOrange = Color(hex: 0xFAD09B)
    static let amber = Color(hex: 0xF7B15B)
    static let darkRating = Color(hex: 0xD9822B)
    /// Round 4: the darkest orange that carries white text at ≥4.5:1 (#D9822B gives 2.9:1).
    static let deepRating = Color(hex: 0xAD5F17)
    /// Round 5, the other way round: a dark orange carrying a white + (3.7:1), the Rating lighter.
    static let darkPlus = Color(hex: 0xC46F1E)
    /// Round 6: the + grey — the app's secondary-text grey with a white + (5.7:1), or its divider
    /// grey (Add Entry's colour before #226) with a black one (14:1). Main actions stay black, the
    /// Rating today's amber.
    static let darkGrey = Color(hex: 0x666666)
    static let lightGrey = Color(hex: 0xD9D9D9)
    /// Round 7: a fully saturated dark orange (HSV 28°, 100%, 82%) on the + alone, white + (3.9:1)
    /// or black + (5.5:1); 3.5:1 off the ground, 2.1:1 off the Rating's amber, which stays as is.
    static let saturated = Color(hex: 0xD16200)

    var label: String {
        switch self {
        case .today: "Black (today)"
        case .plusLight: "+ only · light #FAD09B"
        case .allLight: "All · light #FAD09B"
        case .allAmber: "All · amber #F7B15B"
        case .allAmberDarkRating: "All · amber, Rating #D9822B white"
        case .allAmberDeepRating: "All · amber, Rating #AD5F17 white"
        case .plusDark: "+ only #C46F1E white, Rating #FAD09B"
        case .allDark: "All #C46F1E white, Rating #FAD09B"
        case .greyWhite: "+ grey #666666, white +"
        case .greyBlack: "+ grey #D9D9D9, black +"
        case .satWhite: "+ #D16200, white +"
        case .satBlack: "+ #D16200, black +"
        case .plain: "+ plain: white, black +"
        }
    }

    /// The + buttons.
    var plusFill: Color {
        switch self {
        case .today: .black
        case .plusLight, .allLight: Self.lightOrange
        case .allAmber, .allAmberDarkRating, .allAmberDeepRating: Self.amber
        case .plusDark, .allDark: Self.darkPlus
        case .greyWhite: Self.darkGrey
        case .greyBlack: Self.lightGrey
        case .satWhite, .satBlack: Self.saturated
        // Round 8: the + like every other icon button — ADR-0013's rejected "white +".
        case .plain: .white
        }
    }

    /// Every other main action: filled pills, a dialog's primary, the record button.
    var mainFill: Color {
        switch self {
        case .plusLight, .plusDark, .greyWhite, .greyBlack, .satWhite, .satBlack, .plain: .black
        default: plusFill
        }
    }

    var plusGlyph: Color { [.today, .plusDark, .allDark, .greyWhite, .satWhite].contains(self) ? .white : .black }
    var mainText: Color { [.black, Self.darkPlus].contains(mainFill) ? .white : .black }

    var ratingFill: Color {
        switch self {
        case .allAmberDarkRating: Self.darkRating
        case .allAmberDeepRating: Self.deepRating
        case .plusDark, .allDark: Self.lightOrange
        default: CuratrColor.rating
        }
    }
    var ratingText: Color { [Self.darkRating, Self.deepRating].contains(ratingFill) ? CuratrColor.white : CuratrColor.black }

    static var current: AddColorLook {
        UserDefaults.standard.string(forKey: storageKey).flatMap(AddColorLook.init(rawValue:)) ?? .today
    }

    static let storageKey = "prototype.addColorLook"
    static let borderKey = "prototype.addBorder"
}

#if DEBUG
/// The floating switcher: ‹ look › ring — high-contrast and plainly not part of the design.
struct AddColorPrototypeSwitcher: View {
    @AppStorage(AddColorLook.storageKey) private var look: AddColorLook = .today
    @AppStorage(AddColorLook.borderKey) private var showsBorder = false

    var body: some View {
        HStack(spacing: CuratrSpacing.xs) {
            Button { look = step(-1) } label: { Image(systemName: "chevron.left").frame(width: 32, height: 32) }
            Text(look.label)
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(width: 170)
            Button { look = step(1) } label: { Image(systemName: "chevron.right").frame(width: 32, height: 32) }
            Divider().frame(height: 20).overlay(.yellow.opacity(0.4))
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

    private func step(_ by: Int) -> AddColorLook {
        let all = AddColorLook.allCases
        return all[(all.firstIndex(of: look)! + by + all.count) % all.count]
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
