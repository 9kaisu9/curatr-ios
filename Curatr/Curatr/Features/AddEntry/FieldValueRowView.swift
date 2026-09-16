import SwiftUI

/// One Field's row in the Add Entry form: its display name, the control its Field Type calls for,
/// and the "proposed by Voice Entry" caption when this value hasn't been touched since extraction
/// proposed it. A thin dispatcher — every control's own behaviour lives on the control itself.
struct FieldValueRowView: View {
    let field: FieldDraft
    @Binding var value: FieldValue?
    var isProposed: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            Text(field.displayName)
                .font(.muli(13, bold: true))
                .foregroundStyle(CuratrColor.gray)
            control
            if isProposed {
                ProposedByVoiceLabel()
            }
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
            DateFieldValueControl(value: $value)
        case .boolean:
            BooleanFieldValueControl(value: $value)
        case .singleSelect:
            SingleSelectFieldValueControl(value: $value, options: field.options)
        case .multiSelect:
            MultiSelectFieldValueControl(value: $value, options: field.options)
        case .photo:
            PhotoPlaceholderView(label: field.displayName)
        }
    }
}
