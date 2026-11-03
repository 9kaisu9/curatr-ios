import SwiftUI

/// Light, Dark or Follow System, on the Account's own Profile. Takes effect at once; there's nothing
/// to save. Shaped like `OnOffButtons`, as the same kind of choice.
struct AppearancePicker: View {
    @AppStorage(Appearance.storageKey) private var appearance = Appearance.system

    var body: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            Text("Appearance")
                .curatrText(.rowTitle)
            HStack(spacing: CuratrSpacing.small) {
                ForEach(Appearance.allCases) { choice in
                    button(for: choice)
                }
            }
        }
    }

    private func button(for choice: Appearance) -> some View {
        let isSelected = appearance == choice
        return Button {
            appearance = choice
        } label: {
            Text(choice.title)
                .curatrText(.control)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.vertical, CuratrSpacing.medium)
                .padding(.horizontal, CuratrSpacing.xs)
                .background(isSelected ? CuratrColor.selected : CuratrColor.surface)
                .overlay(
                    RoundedRectangle(cornerRadius: CuratrRadius.large)
                        .stroke(isSelected ? CuratrColor.text : CuratrColor.border, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: CuratrRadius.large))
        }
        .buttonStyle(.curatr)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
