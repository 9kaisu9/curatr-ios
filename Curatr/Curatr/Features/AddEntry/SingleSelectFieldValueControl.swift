import SwiftUI

/// A Single-Select Field's value: its live (non-retired) Options as a row of tappable pills,
/// never a native picker. A retired Option is absent, so it can't be newly picked — unless this
/// value already holds it, when editing an Entry that does: that Entry keeps showing it (CONTEXT.md,
/// Option), so it stays on the row, selected, until another is tapped.
struct SingleSelectFieldValueControl: View {
    @Binding var value: FieldValue?
    let options: [FieldOptionDraft]

    private var shownOptions: [FieldOptionDraft] {
        options.filter { !$0.retired || $0.id == value?.singleSelectID }
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: CuratrSpacing.small) {
                ForEach(shownOptions) { option in
                    pill(for: option)
                }
            }
        }
    }

    private func pill(for option: FieldOptionDraft) -> some View {
        let isSelected = value?.singleSelectID == option.id
        return Button {
            value = .singleSelect(option.id)
        } label: {
            Text(option.name)
                .font(.muli(13, bold: true))
                .foregroundStyle(CuratrColor.black)
                .padding(.horizontal, CuratrSpacing.medium)
                .padding(.vertical, CuratrSpacing.small)
                .background(isSelected ? CuratrColor.primaryActive : CuratrColor.white)
                .curatrPillShape()
        }
        .buttonStyle(.curatr)
    }
}
