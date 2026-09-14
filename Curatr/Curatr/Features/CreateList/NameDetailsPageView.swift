import SwiftUI

/// Page 1 of the create-List flow: Name, description, and the List's Rating configuration —
/// everything that isn't a Field. Rating lives here rather than on the Fields page since Rating
/// is not a Field (per CONTEXT.md), and reuses `RatingSectionView` unchanged.
struct NameDetailsPageView: View {
    @Binding var name: String
    @Binding var description: String
    @Binding var draft: SchemaDraft

    var body: some View {
        ScrollView {
            VStack(spacing: CuratrSpacing.large) {
                Text("Name your List")
                    .font(.muli(20, bold: true))
                    .foregroundStyle(CuratrColor.black)
                    .multilineTextAlignment(.center)
                CuratrTextField(placeholder: "List name", text: $name)
                descriptionField
                RatingSectionView(draft: $draft)
            }
            .padding(.horizontal, CuratrSpacing.screenHorizontal)
            .padding(.vertical, CuratrSpacing.section)
        }
        .background(CuratrColor.background)
    }

    private var descriptionField: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            Text("Description")
                .font(.muli(13, bold: true))
                .foregroundStyle(CuratrColor.gray)
            CuratrCard {
                TextField("Optional", text: $description, axis: .vertical)
                    .font(.muli(14))
                    .lineLimit(3...6)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
