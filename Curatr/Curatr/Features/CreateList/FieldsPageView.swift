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
    /// card can be open at once; collapsing one never forces another shut. Adding a Field is the
    /// exception: it collapses the rest so only the new card is open.
    @State private var expandedFieldIDs: Set<FieldDraft.ID> = []

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: CuratrSpacing.large) {
                    Text("Custom Fields")
                        .curatrText(.modalTitle)
                    Text("Add custom fields to track additional information for each entry.")
                        .curatrText(.secondary)
                    // Worth saying before saving, above all once Describe a List has picked the
                    // Types (#245): a Field's Type is fixed once it holds values (CONTEXT.md, Field).
                    Text("Check each Field's Type before you start adding Entries: once a Field holds values, its Type can't change.")
                        .curatrText(.caption)
                        .fixedSize(horizontal: false, vertical: true)
                    SchemaFieldListView(draft: $draft, expandedFieldIDs: $expandedFieldIDs)
                }
                .padding(.horizontal, CuratrSpacing.screenHorizontal)
                .padding(.top, CuratrSpacing.section)
                .padding(.bottom, CuratrSpacing.section)
            }
            .curatrScrollEdgeLine(atBottom: true)
            .background(CuratrColor.background)
            CreateListPageActions(onBack: onBack, primaryTitle: "Next", primaryAction: onNext)
                .listFlowBar()
        }
    }
}
