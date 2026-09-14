import SwiftUI

/// The Rating half of the Schema builder screen: an on/off pill toggle plus a "require it"
/// checkbox that only appears once Rating is on. Rating is not a Field, so this renders as its
/// own bordered section — styled around `CuratrColor.rating` — rather than living in the Field
/// list above it.
struct RatingSectionView: View {
    @Binding var draft: SchemaDraft

    var body: some View {
        CuratrCard(borderColor: CuratrColor.rating) {
            VStack(alignment: .leading, spacing: CuratrSpacing.medium) {
                HStack {
                    Text("Rating")
                        .font(.muli(16, bold: true))
                        .foregroundStyle(CuratrColor.black)
                    Spacer()
                    togglePill
                }
                if draft.ratingEnabled {
                    CuratrCheckbox(title: "Require a Rating on every Entry", isOn: requiredBinding)
                }
            }
        }
    }

    private var togglePill: some View {
        Button {
            draft.setRatingEnabled(!draft.ratingEnabled)
        } label: {
            Text(draft.ratingEnabled ? "On" : "Off")
                .font(.muli(13, bold: true))
                .foregroundStyle(CuratrColor.black)
                .padding(.horizontal, CuratrSpacing.medium)
                .padding(.vertical, CuratrSpacing.small)
                .frame(minWidth: 52)
                .background(draft.ratingEnabled ? CuratrColor.rating : CuratrColor.white)
                .curatrPillShape()
        }
        .buttonStyle(.curatr)
    }

    private var requiredBinding: Binding<Bool> {
        Binding(
            get: { draft.ratingRequired },
            set: { draft.setRatingRequired($0) }
        )
    }
}
