import SwiftUI

/// Places' half of page 1, beside Rating's and built the same way: whether this List's Entries each
/// record where they happened. A Place is not a Field (ADR-0010), so it lives here rather than in
/// the Field list.
struct PlacesSectionView: View {
    @Binding var draft: SchemaDraft

    var body: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            Text("Places")
                .curatrText(.rowTitle)
            OnOffButtons(isOn: Binding(get: { draft.placesEnabled }, set: { draft.setPlacesEnabled($0) }))
            Text("Record where each Entry happened, picked from Apple Maps.")
                .curatrText(.caption)
            if draft.placesEnabled {
                CuratrCheckbox(title: "Require a Place on every Entry", isOn: requiredBinding)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var requiredBinding: Binding<Bool> {
        Binding(
            get: { draft.placesRequired },
            set: { draft.setPlacesRequired($0) }
        )
    }
}
