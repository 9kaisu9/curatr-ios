import SwiftUI

/// One day, as an outline pill showing it, that opens `curatrCalendarSheet` to change it —
/// in place of the compact `DatePicker`, whose popover is glass (ADR-0012). The day changes as the
/// calendar does, as the compact picker's did; Done just puts the calendar away.
struct CuratrDatePill: View {
    /// What the day is for — "From", "Through" — heading the calendar and, as "From date", naming
    /// the pill to VoiceOver.
    let title: String
    @Binding var date: Date

    @State private var isPicking = false

    var body: some View {
        CuratrPillButton(title: date.formatted(date: .abbreviated, time: .omitted), filled: false, compact: true) {
            isPicking = true
        }
        // Not just the title: the checkbox beside it, which turns this end on, already says that.
        .accessibilityLabel("\(title) date")
        .accessibilityValue(date.formatted(date: .long, time: .omitted))
        .accessibilityHint("Opens a calendar")
        .curatrCalendarSheet(isPresented: $isPicking, title: title, date: $date)
    }
}

#Preview {
    @Previewable @State var date = Date()
    CuratrDatePill(title: "From", date: $date)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(CuratrColor.background)
}
