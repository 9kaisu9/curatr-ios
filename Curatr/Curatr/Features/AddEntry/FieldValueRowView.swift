import SwiftUI

/// One Field's row in the Add Entry form: its display name and the control its Field Type calls
/// for. A thin dispatcher — every control's own behaviour lives on the control itself.
struct FieldValueRowView: View {
    let field: FieldDraft
    @Binding var value: FieldValue?
    var isVoiceFilled: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            FieldLabel(text: field.displayName, isRequired: field.isRequired, isVoiceFilled: isVoiceFilled)
            control
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private var control: some View {
        switch field.type {
        case .text:
            TextFieldValueControl(value: $value)
        case .number:
            NumberFieldValueControl(value: $value, lowerBound: field.lowerBound, upperBound: field.upperBound)
        case .date:
            DateFieldValueControl(title: field.displayName, value: $value)
        case .boolean:
            BooleanFieldValueControl(value: $value)
        case .singleSelect:
            SingleSelectFieldValueControl(value: $value, options: field.options)
        case .multiSelect:
            MultiSelectFieldValueControl(value: $value, options: field.options)
        case .photo:
            PhotoFieldValueControl(value: $value)
        }
    }
}
