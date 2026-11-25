import SwiftUI
import UIKit

/// The one press feedback every tappable control in Curatr shares: a light haptic tap and a brief
/// spring shrink in place (`CuratrPress`), so the builder (and everything after it) feels like the
/// rest of the app rather than a generic iOS form.
struct CuratrButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        let press = CuratrTheme.neobrutalism.drawing.press
        let isPressed = configuration.isPressed
        configuration.label
            .scaleEffect(isPressed ? press.scale : 1)
            .animation(press.animation, value: isPressed)
            .onChange(of: isPressed) { _, isPressed in
                guard isPressed else { return }
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            }
    }
}

extension ButtonStyle where Self == CuratrButtonStyle {
    static var curatr: CuratrButtonStyle { CuratrButtonStyle() }
}
