import SwiftUI

/// A plain text input for a Text Field's value — one tap to fill a free-text value like tasting
/// notes. Clearing the text back to empty is treated as no value, matching every other control's
/// "blank means unset" rule.
struct TextFieldValueControl: View {
    @Binding var value: FieldValue?

    var body: some View {
        CuratrTextField(placeholder: "Type a value", text: textBinding)
    }

    private var textBinding: Binding<String> {
        Binding(
            get: {
                if case let .text(text) = value { return text }
                return ""
            },
            set: { newValue in
                value = newValue.isEmpty ? nil : .text(newValue)
            }
        )
    }
}
