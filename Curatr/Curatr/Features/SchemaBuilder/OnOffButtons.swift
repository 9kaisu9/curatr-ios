import SwiftUI

/// The pair of On/Off buttons a Schema switch that isn't a Field shows — Rating's and Places' — so
/// both read as the same kind of choice, with the same border and active-pill color as every other
/// control in the app.
struct OnOffButtons: View {
    @Binding var isOn: Bool

    var body: some View {
        HStack(spacing: CuratrSpacing.medium) {
            button(title: "On", isSelected: isOn) { isOn = true }
            button(title: "Off", isSelected: !isOn) { isOn = false }
        }
    }

    private func button(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .curatrText(.control)
                .frame(maxWidth: .infinity)
                .padding(.vertical, CuratrSpacing.medium)
                .background(isSelected ? CuratrColor.primaryActive : CuratrColor.white)
                .overlay(
                    RoundedRectangle(cornerRadius: CuratrRadius.large)
                        .stroke(isSelected ? CuratrColor.black : CuratrColor.border, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: CuratrRadius.large))
        }
        .buttonStyle(.curatr)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
