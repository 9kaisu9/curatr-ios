import SwiftUI

@main
struct CuratrApp: App {
    var body: some Scene {
        WindowGroup {
            RootPlaceholderView()
        }
    }
}

/// Placeholder entry point until a real List browser exists. Its one job today is giving the
/// create-List and edit-List flows somewhere to be presented from, as the bottom-sheet modals
/// they're designed to be.
private struct RootPlaceholderView: View {
    @State private var isCreatingList = false
    @State private var isEditingList = false
    @State private var editingRepository = FakeSchemaRepository(
        schemasByListID: [Self.editingListID: EditListFixtures.editingExistingSchema],
        listDetailsByListID: [Self.editingListID: EditListFixtures.editingExistingListDetails]
    )

    private static let editingListID = ListID()

    var body: some View {
        VStack(spacing: CuratrSpacing.medium) {
            CuratrPillButton(title: "New List", action: { isCreatingList = true })
            CuratrPillButton(title: "Edit Existing List", filled: false, action: { isEditingList = true })
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(CuratrColor.background)
        .sheet(isPresented: $isCreatingList) {
            CreateListFlowView(repository: FakeSchemaRepository())
        }
        .sheet(isPresented: $isEditingList) {
            EditListFlowView(listID: Self.editingListID, repository: editingRepository)
        }
    }
}
