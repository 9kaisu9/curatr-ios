import SwiftUI

/// Curatr's icon button: `CuratrIconFace.size` square, in the bordered icon-button shape (a circle, today), holding one SF
/// Symbol — the × that closes a sheet, the chevron that goes back, a nav bar's trailing actions. Every icon-only control in Curatr's own
/// chrome is this one shape (ADR-0012), never a native toolbar item or glass button.
///
/// Its colour follows the same rule as `CuratrPillButton` (ADR-0013): `button`, white in both
/// appearances, the + that adds a List or an Entry included; `isOn` a neutral grey (`switchedOn`)
/// while what it controls is switched on, since it sits on a List's own colours. There's no
/// filled variant. `iconRotation` turns the symbol alone, for a map's compass pointing to north.
/// `accessibilityLabel` is required, since an icon alone says nothing to VoiceOver.
struct CuratrIconButton: View {
    let systemImage: String
    let accessibilityLabel: String
    var isOn: Bool = false
    var iconRotation: Angle = .zero
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            CuratrIconFace(systemImage: systemImage, isOn: isOn, iconRotation: iconRotation)
                .opacity(isEnabled ? 1 : 0.4)
        }
        .buttonStyle(.curatr)
        .accessibilityLabel(accessibilityLabel)
    }
}

/// The face `CuratrIconButton` draws, on its own for a control that brings its own tap handling —
/// a `NavigationLink`, or a `Menu`'s label.
struct CuratrIconFace: View {
    let systemImage: String
    var isOn: Bool = false
    var iconRotation: Angle = .zero

    /// The face, and its symbol's point size, which still scales with Dynamic Type as the
    /// system's default 17 did. Both grew with the 12% bigger text (#290).
    static let size: CGFloat = 45
    static let symbolSize: CGFloat = 19

    @ScaledMetric(relativeTo: .body) private var scaledSymbolSize = CuratrIconFace.symbolSize

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: scaledSymbolSize))
            .rotationEffect(iconRotation)
            .foregroundStyle(isOn ? CuratrColor.text : CuratrColor.onButton)
            .frame(width: Self.size, height: Self.size)
            .curatrShape(
                .iconButton,
                fill: isOn ? CuratrColor.switchedOn : CuratrColor.button,
                // Grey only on the dark grey of `isOn`; a white button's is black (`buttonBorder`).
                border: isOn ? CuratrColor.border : CuratrColor.buttonBorder,
                elevation: .pressable
            )
            .curatrContentShape(.iconButton)
    }
}

#Preview {
    HStack(spacing: CuratrSpacing.medium) {
        CuratrIconButton(systemImage: "chevron.left", accessibilityLabel: "Back") {}
        CuratrIconButton(systemImage: "xmark", accessibilityLabel: "Close") {}
        CuratrIconButton(systemImage: "line.3.horizontal.decrease", accessibilityLabel: "Sort and Filter", isOn: true) {}
        CuratrIconButton(systemImage: "plus", accessibilityLabel: "New List") {}
        CuratrIconButton(systemImage: "ellipsis", accessibilityLabel: "More") {}
            .disabled(true)
    }
    .padding()
    .background(CuratrColor.background)
}
