import SwiftUI

/// Page 1 of the create-List flow: Name, an icon, description, and the List's Rating
/// configuration — everything that isn't a Field. Rating lives here rather than on the Fields
/// page since Rating is not a Field (per CONTEXT.md), and reuses `RatingSectionView` unchanged.
struct NameDetailsPageView: View {
    @Binding var name: String
    @Binding var icon: ListIcon?
    @Binding var description: String
    @Binding var draft: SchemaDraft
    let onNext: () -> Void

    var body: some View {
        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(alignment: .leading, spacing: CuratrSpacing.large) {
                    Text("Basic Information")
                        .font(.muli(20, bold: true))
                        .foregroundStyle(CuratrColor.black)
                    nameAndIconRow
                    descriptionField
                    RatingSectionView(draft: $draft)
                }
                .padding(.horizontal, CuratrSpacing.screenHorizontal)
                .padding(.top, CuratrSpacing.section)
                .padding(.bottom, CuratrSpacing.floatingControlsClearance)
            }
            .background(CuratrColor.background)
            CreateListPageActions(onBack: nil, primaryTitle: "Next", primaryAction: onNext)
        }
    }

    private var nameAndIconRow: some View {
        HStack(alignment: .bottom, spacing: CuratrSpacing.medium) {
            VStack(alignment: .leading, spacing: CuratrSpacing.small) {
                Text("List Name")
                    .font(.muli(13, bold: true))
                    .foregroundStyle(CuratrColor.gray)
                CuratrTextField(placeholder: "e.g. Favorite Restaurants", text: $name)
            }
            IconPickerCompactView(icon: $icon)
        }
    }

    private var descriptionField: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            Text("Description (Optional)")
                .font(.muli(13, bold: true))
                .foregroundStyle(CuratrColor.gray)
            CuratrCard {
                TextField("What is this list for?", text: $description, axis: .vertical)
                    .font(.muli(14))
                    .lineLimit(3...6)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
