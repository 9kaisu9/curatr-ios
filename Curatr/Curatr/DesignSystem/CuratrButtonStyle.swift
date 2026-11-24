import SwiftUI
import UIKit

/// The one press feedback every tappable control in Curatr shares: a light haptic tap, whatever the
/// theme, with the theme's own press (`CuratrPress`) — today a brief spring scale-down — so the
/// builder (and everything after it) feels like the rest of the app rather than a generic iOS form.
struct CuratrButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        PressedLabel(configuration: configuration)
    }

    /// A view of its own, to read the theme from the environment.
    private struct PressedLabel: View {
        let configuration: Configuration

        private let theme = CuratrTheme.neobrutalism
        /// Whether the label casts a shadow when pressed, which a press that pops out lifts it onto.
        @State private var castsShadow = false

        var body: some View {
            let press = theme.drawing.press
            let isPressed = configuration.isPressed
            // A press that pops out lifts only what has a shadow to show; anything else shrinks.
            let shrinks = press.popsOut && !castsShadow
            configuration.label
                .onPreferenceChange(CuratrCastsPressShadowKey.self) { castsShadow = $0 }
                .scaleEffect(isPressed ? (shrinks ? press.shrinkScale : press.scale) : 1)
                .offset(isPressed && !shrinks ? press.offset : .zero)
                .opacity(isPressed ? press.opacity : 1)
                .environment(\.curatrIsPressed, isPressed)
                // This button's own: a button around it has a shadow only if its own shape does.
                .transformPreference(CuratrCastsPressShadowKey.self) { $0 = false }
                .animation(press.animation, value: isPressed)
                .onChange(of: isPressed) { _, isPressed in
                    guard isPressed else { return }
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                }
        }
    }
}

extension ButtonStyle where Self == CuratrButtonStyle {
    static var curatr: CuratrButtonStyle { CuratrButtonStyle() }
}
