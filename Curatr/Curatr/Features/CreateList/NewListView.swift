import SwiftUI

/// The first screen of the create-List flow: collects the List's Name and description, then
/// hands off to `NewSchemaBuilderView` to build its Schema. Visibility isn't collected here —
/// per CONTEXT.md's List entry, a new List always starts Private, changed later in the List's
/// own settings. The actual `SchemaRepository.create` call happens once, at the end of the
/// Schema builder, not here.
struct NewListView: View {
    let repository: SchemaRepository
    var onSaved: (ListID) -> Void = { _ in }

    @State private var name = ""
    @State private var description = ""
    @State private var isBuilderPresented = false

    var body: some View {
        ScrollView {
            VStack(spacing: CuratrSpacing.large) {
                Text("Name your List")
                    .font(.muli(20, bold: true))
                    .foregroundStyle(CuratrColor.black)
                    .multilineTextAlignment(.center)
                CuratrTextField(placeholder: "List name", text: $name)
                descriptionField
                CuratrPillButton(title: "Next", action: continueToSchemaBuilder)
            }
            .padding(.horizontal, CuratrSpacing.screenHorizontal)
            .padding(.vertical, CuratrSpacing.section)
        }
        .background(CuratrColor.background)
        .navigationDestination(isPresented: $isBuilderPresented) {
            NewSchemaBuilderView(
                list: NewList(name: trimmedName, description: trimmedDescription),
                repository: repository,
                onSaved: onSaved
            )
        }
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

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var trimmedDescription: String {
        description.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func continueToSchemaBuilder() {
        guard !trimmedName.isEmpty else { return }
        isBuilderPresented = true
    }
}
