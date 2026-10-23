import SwiftUI

/// Curatr's icon button: a 40pt bordered circle holding one SF Symbol — the × that closes a sheet,
/// the chevron that goes back, a nav bar's trailing actions. Every icon-only control in Curatr's own
/// chrome is this one shape (ADR-0012), never a native toolbar item or glass button.
///
/// `background` defaults to the neutral tone the sheet × has always used; New List passes the
/// beige it has carried since home first showed it. `iconRotation` turns the symbol alone, for a
/// map's compass pointing to north. `accessibilityLabel` is required, since an icon alone says
/// nothing to VoiceOver.
struct CuratrIconButton: View {
    let systemImage: String
    let accessibilityLabel: String
    var background: Color = CuratrColor.lightGray
    var iconRotation: Angle = .zero
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            CuratrIconCircle(systemImage: systemImage, background: background, iconRotation: iconRotation)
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
    var background: Color = CuratrColor.lightGray
    var iconRotation: Angle = .zero
    var foreground: Color = CuratrColor.black

    static let diameter: CGFloat = 40

    var body: some View {
        Image(systemName: systemImage)
            .rotationEffect(iconRotation)
            .foregroundStyle(foreground)
            .frame(width: Self.diameter, height: Self.diameter)
            .background(background)
            .overlay(Circle().stroke(CuratrColor.border, lineWidth: 1))
            .clipShape(Circle())
            .contentShape(Circle())
    }
}

#Preview {
    HStack(spacing: CuratrSpacing.medium) {
        CuratrIconButton(systemImage: "chevron.left", accessibilityLabel: "Back") {}
        CuratrIconButton(systemImage: "xmark", accessibilityLabel: "Close") {}
        CuratrIconButton(systemImage: "plus", accessibilityLabel: "New List", background: CuratrColor.primary) {}
        CuratrIconButton(systemImage: "ellipsis", accessibilityLabel: "More") {}
            .disabled(true)
    }
    .padding()
    .background(CuratrColor.background)
}
