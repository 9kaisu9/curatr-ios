import SwiftUI

/// Light, Dark or Follow System, on the Account's own Profile (CONTEXT.md, Appearance). Takes effect
/// at once, and there's nothing to save. Shaped like `OnOffButtons`, as the same kind of choice.
struct AppearancePicker: View {
    @AppStorage(Appearance.storageKey) private var appearance = Appearance.system

    var body: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            Text("Appearance")
                .curatrText(.rowTitle)
                .accessibilityAddTraits(.isHeader)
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
                .curatrShape(
                    .card,
                    fill: isSelected ? CuratrColor.selected : CuratrColor.atRest,
                    border: isSelected ? CuratrColor.text : CuratrColor.border,
                    elevation: .pressable
                )
        }
        .buttonStyle(.curatr)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
