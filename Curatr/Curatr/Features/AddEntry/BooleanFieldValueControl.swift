import SwiftUI

/// A Boolean Field's value: a two-state Yes/No pill toggle, matching the rest of the app's
/// selection idiom (e.g. `RatingSectionView`'s On/Off row) rather than a native switch.
struct BooleanFieldValueControl: View {
    @Binding var value: FieldValue?

    var body: some View {
        HStack(spacing: CuratrSpacing.medium) {
            pill(title: "Yes", isSelected: isSelected(true)) { value = .boolean(true) }
            pill(title: "No", isSelected: isSelected(false)) { value = .boolean(false) }
        }
    }

    private func isSelected(_ bool: Bool) -> Bool {
        if case let .boolean(current) = value { return current == bool }
        return false
    }

    private func pill(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.muli(14, bold: true))
                .foregroundStyle(CuratrColor.black)
                .frame(maxWidth: .infinity)
                .padding(.vertical, CuratrSpacing.medium)
                .background(isSelected ? CuratrColor.primaryActive : CuratrColor.white)
                .curatrPillShape()
        }
        .buttonStyle(.curatr)
    }
}
