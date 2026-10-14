import SwiftUI

/// The Field list plus its "+ Add Custom Field" button: the piece of the builder shared verbatim
/// between creating a new List (`FieldsPageView`) and editing an existing one
/// (`EditListFlowView`) — same cards, same add button, same expand/collapse behaviour, same
/// widen-to-Multi wiring for a locked Single-Select Field, same drag-to-reorder.
///
/// Each card is a drop destination for another card's drag handle: dropping takes the target's
/// place (`SchemaDraft.moveField(_:toPlaceOf:)`), so a reorder is just another draft edit — saved
/// by Save, discarded by Cancel, and carrying the Field's id so its values stay attached.
struct SchemaFieldListView: View {
    @Binding var draft: SchemaDraft
    @Binding var expandedFieldIDs: Set<FieldDraft.ID>

    /// The card a drag is currently hovering over, outlined so the owner can see where it'll land.
    @State private var dropTargetFieldID: FieldDraft.ID?

    var body: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.medium) {
            fieldList
            addFieldButton
        }
    }

    private var fieldList: some View {
        VStack(spacing: CuratrSpacing.medium) {
            ForEach(Array(draft.fields.enumerated()), id: \.element.id) { index, field in
                FieldCardView(
                    field: binding(for: field),
                    isExpanded: expandedFieldIDs.contains(field.id),
                    onToggleExpanded: { toggleExpanded(field.id) },
                    onDeleteRequested: { draft.deleteField(field.id) },
                    onWidenToMultiSelect: { draft.widenToMultiSelect(field.id) },
                    onRetireOption: { draft.retireOption($0) },
                    onRestoreOption: { draft.restoreOption($0) },
                    onMoveUp: index > 0 ? { moveField(from: index, to: index - 1) } : nil,
                    onMoveDown: index < draft.fields.count - 1 ? { moveField(from: index, to: index + 1) } : nil
                )
                .overlay {
                    if dropTargetFieldID == field.id {
                        RoundedRectangle(cornerRadius: CuratrRadius.large)
                            .stroke(CuratrColor.border, lineWidth: 3)
                    }
                }
                .dropDestination(for: String.self) { items, _ in
                    dropTargetFieldID = nil
                    guard let id = items.first.flatMap(UUID.init(uuidString:)) else { return false }
                    return withAnimation { draft.moveField(id, toPlaceOf: field.id) }
                } isTargeted: { isTargeted in
                    if isTargeted {
                        dropTargetFieldID = field.id
                    } else if dropTargetFieldID == field.id {
                        dropTargetFieldID = nil
                    }
                }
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

    private func moveField(from sourceIndex: Int, to destinationIndex: Int) {
        withAnimation { draft.moveField(from: sourceIndex, to: destinationIndex) }
    }

    private func toggleExpanded(_ id: FieldDraft.ID) {
        if expandedFieldIDs.contains(id) {
            expandedFieldIDs.remove(id)
        } else {
            expandedFieldIDs.insert(id)
        }
    }
}
