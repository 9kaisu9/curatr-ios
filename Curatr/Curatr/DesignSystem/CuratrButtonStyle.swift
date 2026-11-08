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

        @CuratrThemed private var theme

        var body: some View {
            let press = theme.drawing.press
            let isPressed = configuration.isPressed
            configuration.label
                .scaleEffect(isPressed ? press.scale : 1)
                .offset(isPressed ? press.offset : .zero)
                .opacity(isPressed ? press.opacity : 1)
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
