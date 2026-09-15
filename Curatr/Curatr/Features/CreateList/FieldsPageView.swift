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
                    SchemaFieldListView(draft: $draft, expandedFieldIDs: $expandedFieldIDs)
                }
                .padding(.horizontal, CuratrSpacing.screenHorizontal)
                .padding(.top, CuratrSpacing.section)
                .padding(.bottom, CuratrSpacing.floatingControlsClearance)
            }
            .background(CuratrColor.background)
            CreateListPageActions(onBack: onBack, primaryTitle: "Next", primaryAction: onNext)
        }
    }
}
