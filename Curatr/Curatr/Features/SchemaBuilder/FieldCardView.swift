import SwiftUI

/// One Field in the builder's Field list: a name entry, a Required checkbox, and a delete
/// control, all inside a single expanding card — collapsed, it shows just the display name.
struct FieldCardView: View {
    @Binding var field: FieldDraft
    var isExpanded: Bool
    var onToggleExpanded: () -> Void
    var onDeleteRequested: () -> Void

    private var displayName: String {
        field.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "Field #\(field.position + 1)"
            : field.name
    }

    var body: some View {
        CuratrCard {
            VStack(alignment: .leading, spacing: CuratrSpacing.medium) {
                header
                if isExpanded {
                    expandedContent
                }
            }
        }
    }

    private var header: some View {
        Button(action: onToggleExpanded) {
            HStack {
                Text(displayName)
                    .font(.muli(16, bold: true))
                    .foregroundStyle(CuratrColor.black)
                Spacer()
                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                    .foregroundStyle(CuratrColor.gray)
            }
        }
        .buttonStyle(.curatr)
    }

    private var expandedContent: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.medium) {
            CuratrTextField(placeholder: "Field name", text: $field.name)
            CuratrCheckbox(title: "Required field", isOn: $field.isRequired)
            Button(action: onDeleteRequested) {
                Text("Delete")
                    .font(.muli(14, bold: true))
                    .foregroundStyle(CuratrColor.error)
            }
            .buttonStyle(.curatr)
        }
    }
}
