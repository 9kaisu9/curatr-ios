import SwiftUI

/// A Date Field's value: tapping the pill expands an inline wheel picker with its own Cancel/Set
/// row, never a modal sheet — the same idiom the rest of the app uses for picking a date.
struct DateFieldValueControl: View {
    @Binding var value: FieldValue?

    @State private var isExpanded = false
    @State private var pendingDate = Date()

    var body: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            Button(action: toggle) {
                Text(displayText)
                    .font(.muli(14))
                    .foregroundStyle(CuratrColor.black)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, CuratrSpacing.medium)
                    .frame(height: 50)
                    .background(CuratrColor.white)
                    .overlay(Capsule().stroke(CuratrColor.border, lineWidth: 1))
                    .clipShape(Capsule())
            }
            .buttonStyle(.curatr)

            if isExpanded {
                DatePicker("", selection: $pendingDate, displayedComponents: .date)
                    .datePickerStyle(.wheel)
                    .labelsHidden()
                HStack(spacing: CuratrSpacing.medium) {
                    CuratrPillButton(title: "Cancel", filled: false, fillWidth: true, action: { isExpanded = false })
                    CuratrPillButton(title: "Set", fillWidth: true, action: commit)
                }
            }
        }
    }

    private var displayText: String {
        if case let .date(date) = value {
            return date.formatted(date: .abbreviated, time: .omitted)
        }
        return "Set a date"
    }

    private func toggle() {
        if case let .date(date) = value {
            pendingDate = date
        } else {
            pendingDate = Date()
        }
        isExpanded.toggle()
    }

    private func commit() {
        value = .date(pendingDate)
        isExpanded = false
    }
}
