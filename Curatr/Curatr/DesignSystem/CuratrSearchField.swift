import SwiftUI

/// Curatr's search field, in the page rather than the system's glass search bar (ADR-0012):
/// `CuratrTextField`'s pill with a magnifier in front and, while there's text, a button that clears
/// it. Return puts the keyboard away; the search itself runs as it's typed, wherever `text` goes.
struct CuratrSearchField: View {
    let prompt: String
    @Binding var text: String

    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: CuratrSpacing.small) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(CuratrColor.gray)
                .accessibilityHidden(true)
            TextField(prompt, text: $text)
                .curatrText(.body)
                .tint(CuratrColor.black)
                .focused($isFocused)
                .submitLabel(.search)
                .onSubmit { isFocused = false }
                .autocorrectionDisabled()
                .accessibilityLabel(prompt)
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(CuratrColor.gray)
                }
                .buttonStyle(.curatr)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, CuratrSpacing.medium)
        .frame(minHeight: 50)
        .background(CuratrColor.white)
        .curatrPillShape()
    }
}

/// One day, as an outline pill showing it, that opens a calendar in a `curatrSheet` to change it —
/// in place of the compact `DatePicker`, whose popover is glass (ADR-0012). The day changes as the
/// calendar does, as the compact picker's did; Done just puts the calendar away.
struct CuratrDatePill: View {
    /// What the day is for — "From", "Through" — heading the calendar and naming the pill to
    /// VoiceOver.
    let title: String
    @Binding var date: Date

    @State private var isPicking = false

    var body: some View {
        Button { isPicking = true } label: {
            Text(date.formatted(date: .abbreviated, time: .omitted))
                .curatrText(.control)
                .padding(.horizontal, CuratrSpacing.medium)
                .frame(minHeight: 36)
                .background(CuratrColor.white)
                .curatrPillShape()
        }
        .buttonStyle(.curatr)
        .accessibilityLabel(title)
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
    @Previewable @State var text = "Pad"
    @Previewable @State var date = Date()
    VStack(spacing: CuratrSpacing.large) {
        CuratrSearchField(prompt: "Search by Name", text: $text)
        CuratrSearchField(prompt: "Search by Name or Place", text: .constant(""))
        CuratrDatePill(title: "From", date: $date)
    }
    .padding(CuratrSpacing.screenHorizontal)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(CuratrColor.background)
}
