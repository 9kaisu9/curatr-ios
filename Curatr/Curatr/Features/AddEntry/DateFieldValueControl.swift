import SwiftUI

/// A Date Field's value: tapping the pill opens `curatrCalendarSheet`, the same one a Date filter
/// uses. Done sets the day and closing leaves the value as it was, so browsing the calendar never
/// sets a date; Clear empties a Field that has one.
struct DateFieldValueControl: View {
    /// The Field's display name, heading the calendar.
    let title: String
    @Binding var value: FieldValue?

    @State private var isPicking = false
    @State private var pendingDate = Date()

    var body: some View {
        Button(action: open) {
            Text(displayText)
                .curatrText(.body)
                .frame(maxWidth: .infinity, alignment: .leading)
                .curatrFieldPill()
        }
        .buttonStyle(.curatr)
        .accessibilityIdentifier("DateFieldPill")
        .accessibilityHint("Opens a calendar")
        .curatrCalendarSheet(
            isPresented: $isPicking,
            title: title,
            date: $pendingDate,
            onDone: commit,
            onClear: value == nil ? nil : { value = nil }
        )
    }

    private var displayText: String {
        value?.date.map { CalendarDay.formatted($0) } ?? "Set a date"
    }

    private func open() {
        pendingDate = value?.date.map { CalendarDay.pickerDate(for: $0) } ?? Date()
        isPicking = true
    }

    private func commit() {
        value = .date(CalendarDay.value(forPicked: pendingDate))
    }
}
