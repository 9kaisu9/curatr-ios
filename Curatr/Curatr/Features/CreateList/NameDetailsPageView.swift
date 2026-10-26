import SwiftUI

/// Page 1 of the create-List flow: Name, an icon, description, and the List's Rating and Places
/// configuration — everything that isn't a Field. Rating and Places live here rather than on the
/// Fields page since neither is a Field (per CONTEXT.md and ADR-0010).
struct NameDetailsPageView: View {
    @Binding var name: String
    @Binding var icon: ListIcon?
    @Binding var description: String
    @Binding var draft: SchemaDraft
    let onNext: () -> Void
    /// Opens the Starters to fill this List in from (#179) — Create List only, so `nil` hides it.
    var onUseStarter: (() -> Void)?

    var body: some View {
        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(alignment: .leading, spacing: CuratrSpacing.large) {
                    Text("Basic Information")
                        .curatrText(.modalTitle)
                    nameAndIconRow
                    PhotoCardColorSection(icon: $icon, name: name, description: description)
                    if let onUseStarter {
                        // Quiet on purpose: blank is the default, a Starter is there for whoever wants one.
                        Button(action: onUseStarter) {
                            Label("Need an idea? Use a Starter", systemImage: "sparkles")
                                .curatrText(.control)
                        }
                        .buttonStyle(.curatr)
                    }
                    descriptionField
                    RatingSectionView(draft: $draft)
                    PlacesSectionView(draft: $draft)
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
                    .curatrText(.label)
                CuratrTextField(placeholder: "e.g. Favorite Restaurants", text: $name)
            }
            IconPickerCompactView(icon: $icon)
        }
    }

    private var descriptionField: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            Text("Description (Optional)")
                .curatrText(.label)
            CuratrCard {
                TextField("What is this list for?", text: $description, axis: .vertical)
                    .curatrText(.body)
                    .lineLimit(3...6)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
