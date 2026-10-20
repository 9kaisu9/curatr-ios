import SwiftUI

/// One day, as an outline pill showing it, that opens a calendar in a `curatrSheet` to change it —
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
        .curatrSheet(isPresented: $isPicking, detents: [.fraction(0.7), .large]) {
            VStack(spacing: 0) {
                CuratrModalHeader(title: title) { isPicking = false }
                ScrollView {
                    VStack(spacing: CuratrSpacing.large) {
                        DatePicker(title, selection: $date, displayedComponents: .date)
                            .datePickerStyle(.graphical)
                            .labelsHidden()
                            .tint(CuratrColor.black)
                        CuratrPillButton(title: "Done", fillWidth: true) { isPicking = false }
                    }
                    .padding(.horizontal, CuratrSpacing.screenHorizontal)
                    .padding(.vertical, CuratrSpacing.large)
                }
            }
            .background(CuratrColor.background)
        }
    }
}

#Preview {
    @Previewable @State var date = Date()
    CuratrDatePill(title: "From", date: $date)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(CuratrColor.background)
}
