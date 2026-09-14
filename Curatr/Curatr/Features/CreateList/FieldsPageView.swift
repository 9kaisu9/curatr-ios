import SwiftUI

/// Page 2 of the create-List flow: the Field list. Starts on a blank prompt; adding a Field
/// expands it in place. A thin renderer over `SchemaDraft` — every rule it enforces (blank names
/// block save, deleting a Field removes it outright) lives on the draft itself.
struct FieldsPageView: View {
    @Binding var draft: SchemaDraft

    @State private var expandedFieldID: FieldDraft.ID?

    var body: some View {
        ScrollView {
            VStack(spacing: CuratrSpacing.large) {
                if hasFields {
                    fieldList
                } else {
                    blankPrompt
                }
            }
            .padding(.horizontal, CuratrSpacing.screenHorizontal)
            .padding(.vertical, CuratrSpacing.section)
        }
        .background(CuratrColor.background)
    }

    private var hasFields: Bool { !draft.fields.isEmpty }

    private var blankPrompt: some View {
        VStack(spacing: CuratrSpacing.large) {
            Text("What do you want to track?")
                .font(.muli(20, bold: true))
                .foregroundStyle(CuratrColor.black)
                .multilineTextAlignment(.center)
            Text("Every List starts with Name, a photo, and a Rating for free.")
                .font(.muli(14))
                .foregroundStyle(CuratrColor.gray)
                .multilineTextAlignment(.center)
            CuratrPillButton(title: "Add your first Field", action: addField)
        }
    }

    private var fieldList: some View {
        VStack(spacing: CuratrSpacing.medium) {
            ForEach(draft.fields) { field in
                FieldCardView(
                    field: binding(for: field),
                    isExpanded: expandedFieldID == field.id,
                    onToggleExpanded: { toggleExpanded(field.id) },
                    onDeleteRequested: { draft.deleteField(field.id) }
                )
            }
            CuratrPillButton(title: "Add another Field", filled: false, action: addField)
        }
    }

    private func binding(for field: FieldDraft) -> Binding<FieldDraft> {
        Binding(
            get: { field },
            set: { draft.updateField($0) }
        )
    }

    private func addField() {
        let id = draft.addField(type: .text)
        expandedFieldID = id
    }

    private func toggleExpanded(_ id: FieldDraft.ID) {
        expandedFieldID = (expandedFieldID == id) ? nil : id
    }
}
