import SwiftUI

/// Page 1 of the create-List flow: Name, an icon, its card and font colours, description, and the
/// List's Rating and Places configuration — everything that isn't a Field. Rating and Places live here rather than on the
/// Fields page since neither is a Field (per CONTEXT.md and ADR-0010).
struct NameDetailsPageView: View {
    @Binding var name: String
    @Binding var icon: ListIcon?
    @Binding var cardColor: ListColor
    @Binding var fontColor: ListColor
    @Binding var description: String
    @Binding var draft: SchemaDraft
    let onNext: () -> Void
    /// Opens the Starters to fill this List in from (#179) — Create List only, so `nil` hides it.
    var onUseStarter: (() -> Void)?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: CuratrSpacing.large) {
                    Text("Basic Information")
                        .curatrText(.modalTitle)
                    nameAndIconRow
                    colorRow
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
                .padding(.bottom, CuratrSpacing.section)
            }
            .curatrScrollEdgeLine(atBottom: true)
            .background(CuratrColor.background)
            CreateListPageActions(onBack: nil, primaryTitle: "Next", primaryAction: onNext)
                .listFlowBar()
        }
    }

    private var nameAndIconRow: some View {
        HStack(alignment: .bottom, spacing: CuratrSpacing.medium) {
            VStack(alignment: .leading, spacing: CuratrSpacing.small) {
                Text("List Name")
                    .curatrText(.rowTitle)
                CuratrTextField(placeholder: "e.g. Favorite Restaurants", text: $name)
                    // Typing stops at the limit, and a paste past it is cut back to it.
                    .onChange(of: name) { name = ListDetails.capped(name: name) }
            }
            IconPickerCompactView(icon: $icon, cardColor: cardColor, fontColor: fontColor)
        }
    }

    private var colorRow: some View {
        let pair = ListColorPair(card: cardColor, font: fontColor)
        return dynamicTypeSize.sideBySideLayout {
            ListColorField(title: "Card Color", selection: $cardColor, drawnAsDefault: pair.cardIsDefault ? pair.drawnCard : nil)
            ListColorField(title: "Font Color", selection: $fontColor, drawnAsDefault: pair.fontIsDefault ? pair.drawnFont : nil)
        }
    }

    private var descriptionField: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            Text("Description (Optional)")
                .curatrText(.rowTitle)
            TextField("What is this list for?", text: $description, axis: .vertical)
                .curatrText(.body)
                .lineLimit(3...6)
                .curatrTextArea()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
