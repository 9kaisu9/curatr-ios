import SwiftUI

@main
struct CuratrApp: App {
    @State private var authSessionStore = AuthSessionStore(client: SupabaseConfig.client)

    var body: some Scene {
        WindowGroup {
            if authSessionStore.accountSession != nil {
                RootPlaceholderView()
            } else {
                SignInView(store: authSessionStore)
            }
        }
    }
}

/// Placeholder entry point until a real List browser exists. Its one job today is giving the
/// create-List and edit-List flows somewhere to be presented from, as the bottom-sheet modals
/// they're designed to be.
private struct RootPlaceholderView: View {
    @State private var isCreatingList = false
    @State private var isEditingList = false
    @State private var isAddingEntry = false
    @State private var editingRepository = FakeSchemaRepository(
        schemasByListID: [Self.editingListID: EditListFixtures.editingExistingSchema],
        listDetailsByListID: [Self.editingListID: EditListFixtures.editingExistingListDetails]
    )
    @State private var entryRepository = FakeEntryRepository()
    private let entryExtractor = FakeEntryExtractor()

    private static let editingListID = ListID()

    var body: some View {
        VStack(spacing: CuratrSpacing.medium) {
            CuratrPillButton(title: "New List", action: { isCreatingList = true })
            CuratrPillButton(title: "Edit Existing List", filled: false, action: { isEditingList = true })
            CuratrPillButton(title: "Add Entry", filled: false, action: { isAddingEntry = true })
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(CuratrColor.background)
        .sheet(isPresented: $isCreatingList) {
            CreateListFlowView(repository: FakeSchemaRepository())
        }
        .sheet(isPresented: $isEditingList) {
            EditListFlowView(listID: Self.editingListID, repository: editingRepository)
        }
        .sheet(isPresented: $isAddingEntry) {
            AddEntryView(
                listID: AddEntryFixtures.listID,
                schema: AddEntryFixtures.schema,
                entryRepository: entryRepository,
                entryExtractor: entryExtractor
            )
        }
    }
}
