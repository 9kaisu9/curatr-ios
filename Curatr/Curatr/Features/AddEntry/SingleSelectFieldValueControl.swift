import SwiftUI

/// A Single-Select Field's value: its live (non-retired) Options as a row of tappable pills,
/// never a native picker. A retired Option is absent entirely, so it can't be picked for a new
/// Entry.
struct SingleSelectFieldValueControl: View {
    @Binding var value: FieldValue?
    let options: [FieldOptionDraft]

    private var liveOptions: [FieldOptionDraft] { options.filter { !$0.retired } }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: CuratrSpacing.small) {
                ForEach(liveOptions) { option in
                    pill(for: option)
                }
            }
        }
    }

    private func pill(for option: FieldOptionDraft) -> some View {
        let isSelected: Bool = {
            if case let .singleSelect(id) = value { return id == option.id }
            return false
        }()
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
