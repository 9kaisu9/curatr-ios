import SwiftUI

@main
struct CuratrApp: App {
    var body: some Scene {
        WindowGroup {
            // Placeholder entry point until the real create-List flow (which collects the
            // List's own name before reaching the builder) exists.
            NewSchemaBuilderView(listName: "Untitled List", repository: FakeSchemaRepository())
        }
    }
}
