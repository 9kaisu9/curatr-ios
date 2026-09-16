import SwiftUI

/// A Multi-Select Field's value: the same live-Options pill row as `SingleSelectFieldValueControl`,
/// letting more than one be tapped — identical to Single-Select except for the tap count.
struct MultiSelectFieldValueControl: View {
    @Binding var value: FieldValue?
    let options: [FieldOptionDraft]

    private var liveOptions: [FieldOptionDraft] { options.filter { !$0.retired } }

    private var selectedIDs: [FieldOptionDraft.ID] {
        if case let .multiSelect(ids) = value { return ids }
        return []
    }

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
        let isSelected = selectedIDs.contains(option.id)
        return Button {
            toggle(option.id)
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

    private func toggle(_ id: FieldOptionDraft.ID) {
        var ids = selectedIDs
        if let index = ids.firstIndex(of: id) {
            ids.remove(at: index)
        } else {
            ids.append(id)
        }
        value = ids.isEmpty ? nil : .multiSelect(ids)
    }
}
