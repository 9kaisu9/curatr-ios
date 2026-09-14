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
/// create-List flow somewhere to be presented from, as the bottom-sheet modal it's designed to be.
private struct RootPlaceholderView: View {
    @State private var isCreatingList = false

    var body: some View {
        VStack {
            CuratrPillButton(title: "New List", action: { isCreatingList = true })
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(CuratrColor.background)
        .sheet(isPresented: $isCreatingList) {
            CreateListFlowView(repository: FakeSchemaRepository())
        }
    }
}
