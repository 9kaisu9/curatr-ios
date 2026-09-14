import SwiftUI

/// Page 2 of the create-List flow: the Field list. Always shows the title, subtitle, and any
/// existing Fields, with a persistent "+ Add Custom Field" button below — matching the RN
/// reference's structure. A thin renderer over `SchemaDraft` — every rule it enforces (blank
/// names block save, deleting a Field removes it outright) lives on the draft itself.
struct FieldsPageView: View {
    @Binding var draft: SchemaDraft
    let onBack: () -> Void
    let onNext: () -> Void

    /// Every currently-expanded Field's id — a `Set`, not a single optional, so more than one
    /// card can be open at once; collapsing one never forces another shut.
    @State private var expandedFieldIDs: Set<FieldDraft.ID> = []

    var body: some View {
        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(alignment: .leading, spacing: CuratrSpacing.large) {
                    Text("Custom Fields")
                        .font(.muli(20, bold: true))
                        .foregroundStyle(CuratrColor.black)
                    Text("Add custom fields to track additional information for each entry.")
                        .font(.muli(14))
                        .foregroundStyle(CuratrColor.gray)
                    fieldList
                    addFieldButton
                }
                .padding(.horizontal, CuratrSpacing.screenHorizontal)
                .padding(.top, CuratrSpacing.section)
                .padding(.bottom, CuratrSpacing.floatingControlsClearance)
            }
            .background(CuratrColor.background)
            CreateListPageActions(onBack: onBack, primaryTitle: "Next", primaryAction: onNext)
        }
    }

    private var fieldList: some View {
        VStack(spacing: CuratrSpacing.medium) {
            ForEach(draft.fields) { field in
                FieldCardView(
                    field: binding(for: field),
                    isExpanded: expandedFieldIDs.contains(field.id),
                    onToggleExpanded: { toggleExpanded(field.id) },
                    onDeleteRequested: { draft.deleteField(field.id) }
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
