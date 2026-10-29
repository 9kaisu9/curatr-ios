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

    var body: some View {
        Image(systemName: systemImage)
            .rotationEffect(iconRotation)
            .foregroundStyle(filled ? CuratrColor.white : CuratrColor.black)
            .frame(width: Self.diameter, height: Self.diameter)
            .background(background)
            .overlay(Circle().stroke(CuratrColor.border, lineWidth: 1))
            .clipShape(Circle())
            .contentShape(Circle())
    }

    private var background: Color {
        if filled { return CuratrColor.black }
        return isOn ? CuratrColor.primaryActive : CuratrColor.white
    }
}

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
