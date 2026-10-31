import SwiftUI

/// What Create List opens with: a Starter's Name, icon and Schema, or — from "+" and Start from
/// Scratch — nothing at all.
struct NewListStart: Identifiable {
    let id = UUID()
    let starter: Starter?

    /// The blank builder, from "+" or Start from Scratch.
    static var scratch: NewListStart { NewListStart(starter: nil) }
}

extension EnvironmentValues {
    /// Pushes a List's Entries onto home's `NavigationStack` — how a List just created is opened
    /// from wherever it was created (#179).
    @Entry var openList: @MainActor (ListSummary) -> Void = { _ in }
    /// Opens a List with Add Entry already over it — a List card's long-press. nil where there's no
    /// stack to open it on, and the card offers no Add Entry.
    @Entry var addEntryToList: (@MainActor (ListSummary) -> Void)? = nil
}

extension View {
    /// Create List as a sheet, opening the new List once it closes having saved one, so the next
    /// thing done with a List just made — adding to it — is right there (#179). `onDismiss` runs
    /// either way, for refetching.
    func createListSheet(
        _ start: Binding<NewListStart?>,
        repository: SchemaRepository,
        onDismiss: @escaping () -> Void
    ) -> some View {
        modifier(CreateListSheet(start: start, repository: repository, onDismiss: onDismiss))
    }
}

private struct CreateListSheet: ViewModifier {
    @Binding var start: NewListStart?
    let repository: SchemaRepository
    let onDismiss: () -> Void

    /// Held until the sheet has gone: pushing while it's still dismissing would be dropped.
    @State private var created: ListSummary?
    @Environment(\.openList) private var openList

    func body(content: Content) -> some View {
        content.curatrSheet(item: $start, onDismiss: {
            onDismiss()
            if let created {
                self.created = nil
                openList(created)
            }
        }) { start in
            CreateListFlowView(repository: repository, starter: start.starter) { created = $0 }
        }
    }
}
