import SwiftUI

/// The Field list plus its "+ Add Custom Field" button: the piece of the builder shared verbatim
/// between creating a new List (`FieldsPageView`) and editing an existing one
/// (`EditSchemaFlowView`) — same cards, same add button, same expand/collapse behaviour, same
/// widen-to-Multi wiring for a locked Single-Select Field.
struct SchemaFieldListView: View {
    @Binding var draft: SchemaDraft
    @Binding var expandedFieldIDs: Set<FieldDraft.ID>

    var body: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.medium) {
            fieldList
            addFieldButton
        }
    }

    private var fieldList: some View {
        VStack(spacing: CuratrSpacing.medium) {
            ForEach(draft.fields) { field in
                FieldCardView(
                    field: binding(for: field),
                    isExpanded: expandedFieldIDs.contains(field.id),
                    onToggleExpanded: { toggleExpanded(field.id) },
                    onDeleteRequested: { draft.deleteField(field.id) },
                    onWidenToMultiSelect: { draft.widenToMultiSelect(field.id) },
                    onRetireOption: { draft.retireOption($0) },
                    onRestoreOption: { draft.restoreOption($0) }
                )
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var addFieldButton: some View {
        Button(action: addField) {
            Text("+ Add Custom Field")
                .font(.muli(20))
                .foregroundStyle(CuratrColor.gray)
                .frame(maxWidth: .infinity)
                .padding(CuratrSpacing.cardPadding)
                .background(CuratrColor.white)
                .overlay(
                    RoundedRectangle(cornerRadius: CuratrRadius.large)
                        .stroke(CuratrColor.border, lineWidth: 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: CuratrRadius.large))
        }
        .buttonStyle(.curatr)
    }

    private func binding(for field: FieldDraft) -> Binding<FieldDraft> {
        Binding(
            get: { field },
            set: { draft.updateField($0) }
        )
    }

    private func addField() {
        let id = draft.addField(type: .text)
        expandedFieldIDs.insert(id)
    }

    private func toggleExpanded(_ id: FieldDraft.ID) {
        if expandedFieldIDs.contains(id) {
            expandedFieldIDs.remove(id)
        } else {
            expandedFieldIDs.insert(id)
        }
    }
}
