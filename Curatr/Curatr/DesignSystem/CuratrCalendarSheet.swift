import SwiftUI

extension View {
    /// The app's one way to pick a day: a calendar in a `curatrSheet`, under a `CuratrModalHeader`.
    /// The calendar stays Apple's graphical `DatePicker`, tinted black.
    ///
    /// `date` changes as the calendar does. A caller that only keeps the day on Done binds a draft
    /// and commits it in `onDone`, so closing or swiping the sheet away leaves its value alone.
    /// Passing `onClear` offers Clear beside Done.
    func curatrCalendarSheet(
        isPresented: Binding<Bool>,
        title: String,
        date: Binding<Date>,
        onDone: @escaping () -> Void = {},
        onClear: (() -> Void)? = nil
    ) -> some View {
        curatrSheet(isPresented: isPresented, detents: [.fraction(0.7), .large]) {
            VStack(spacing: 0) {
                CuratrModalHeader(title: title) { isPresented.wrappedValue = false }
                ScrollView {
                    VStack(spacing: CuratrSpacing.large) {
                        DatePicker(title, selection: date, displayedComponents: .date)
                            .datePickerStyle(.graphical)
                            .labelsHidden()
                            .tint(CuratrColor.text)
                        HStack(spacing: CuratrSpacing.medium) {
                            if let onClear {
                                CuratrPillButton(title: "Clear", filled: false, fillWidth: true) {
                                    onClear()
                                    isPresented.wrappedValue = false
                                }
                            }
                            CuratrPillButton(title: "Done", fillWidth: true) {
                                onDone()
                                isPresented.wrappedValue = false
                            }
                        }
                    }
                    .padding(.horizontal, CuratrSpacing.screenHorizontal)
                    .padding(.vertical, CuratrSpacing.large)
                }
            }
            .background(CuratrColor.background)
        }
    }
}
