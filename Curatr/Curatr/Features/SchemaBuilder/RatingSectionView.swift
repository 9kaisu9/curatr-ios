import SwiftUI

/// The Rating half of page 1: a mini-header ("Rating") matching "List Name"/"Description
/// (Optional)"'s label style, two On/Off buttons below it, and a "require it" checkbox that only
/// appears once Rating is on. Rating is not a Field, so this lives here rather than in the Field
/// list — but otherwise carries no visual identity of its own, sharing the same border and
/// active-pill color as every other control in the app (Field-Type pills, the Visibility picker).
struct RatingSectionView: View {
    @Binding var draft: SchemaDraft

    var body: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            Text("Rating")
                .curatrText(.rowTitle)
            OnOffButtons(isOn: Binding(get: { draft.ratingEnabled }, set: { draft.setRatingEnabled($0) }))
            if draft.ratingEnabled {
                CuratrCheckbox(title: "Require a Rating on every Entry", isOn: requiredBinding)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var requiredBinding: Binding<Bool> {
        Binding(
            get: { draft.ratingRequired },
            set: { draft.setRatingRequired($0) }
        )
    }
}
