import SwiftUI

@main
struct CuratrApp: App {
    var body: some Scene {
        WindowGroup {
            // Placeholder entry point until real navigation (a List browser to create from) exists.
            NavigationStack {
                NewListView(repository: FakeSchemaRepository())
            }
        }
    }
}
