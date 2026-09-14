import SwiftUI
import UIKit

/// The one press feedback every tappable control in Curatr shares: a light haptic tap
/// paired with a brief spring scale-down, so the builder (and everything after it) feels
/// like the rest of the app rather than a generic iOS form.
struct CuratrButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
            .onChange(of: configuration.isPressed) { _, isPressed in
                guard isPressed else { return }
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            }
    }
}

extension ButtonStyle where Self == CuratrButtonStyle {
    static var curatr: CuratrButtonStyle { CuratrButtonStyle() }
}
