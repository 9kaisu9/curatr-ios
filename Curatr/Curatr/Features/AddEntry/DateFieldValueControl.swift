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
        value?.date.map { CalendarDay.formatted($0) } ?? "Set a date"
    }

    private func toggle() {
        pendingDate = value?.date.map { CalendarDay.pickerDate(for: $0) } ?? Date()
        isExpanded.toggle()
    }

    private func commit() {
        value = .date(CalendarDay.value(forPicked: pendingDate))
        isExpanded = false
    }
}
