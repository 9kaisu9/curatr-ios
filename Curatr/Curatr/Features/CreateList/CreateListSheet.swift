import SwiftUI

/// What Create List opens with: a Starter's Name, icon and Schema, or — from "+" and Start from
/// Scratch — nothing at all.
struct NewListStart: Identifiable {
    let id = UUID()
    let starter: Starter?
}

extension EnvironmentValues {
    /// Pushes a List's Entries onto home's `NavigationStack` — how a List just created is opened
    /// from wherever it was created (#179).
    @Entry var openList: @MainActor (ListSummary) -> Void = { _ in }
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

/// What an Account that owns no Lists sees wherever its Lists would be (#179): the Starters, each a
/// List card that fills in Create List, and Start from Scratch for the blank builder.
struct StartersView: View {
    let onStart: (NewListStart) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.medium) {
            VStack(alignment: .leading, spacing: CuratrSpacing.xs) {
                Text("Start your first List")
                    .curatrText(.screenTitle)
                Text("Rate anything. Pick a Starter to change as you like, or build your own.")
                    .curatrText(.secondary)
            }
            ListGridLayout {
                ForEach(Starter.all) { starter in
                    Button { onStart(NewListStart(starter: starter)) } label: {
                        ListCardFace(details: ListDetails(name: starter.name, icon: starter.icon))
                    }
                    .buttonStyle(.curatr)
                    .accessibilityLabel("\(starter.name), Starter")
                }
            }
            CuratrPillButton(title: "Start from Scratch", filled: false, fillWidth: true) {
                onStart(NewListStart(starter: nil))
            }
            .padding(.top, CuratrSpacing.small)
        }
    }
}
