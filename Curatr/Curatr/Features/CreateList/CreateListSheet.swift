import SwiftUI

/// What Create List opens with: a Starter's Name, icon and Schema, Describe a List already up
/// (#245), or — from "+" and Start from Scratch — nothing at all.
struct NewListStart: Identifiable {
    let id = UUID()
    let starter: Starter?
    var describesFirst = false

    /// The blank builder, from "+" or Start from Scratch.
    static var scratch: NewListStart { NewListStart(starter: nil) }
    /// The blank builder with Describe a List over it, from beside the Starters.
    static var describe: NewListStart { NewListStart(starter: nil, describesFirst: true) }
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
            CreateListGate(repository: repository, start: start) { created = $0 }
        }
    }
}

/// Create List, or — for an Account at the List limit — the paywall first, before anything is
/// filled in, whether it came from "+" or a Starter (#249). Subscribing there carries on into Create
/// List in the same sheet. The check is the server's advisory count: if it can't be read, Create
/// List opens anyway, and the server's own refusal on save brings the paywall then.
private struct CreateListGate: View {
    let repository: SchemaRepository
    let start: NewListStart
    let onSaved: (ListSummary) -> Void

    private enum Phase: Equatable {
        case checking
        case paywall(limit: Int?)
        case creating
    }

    @Environment(\.curatrPro) private var curatrPro
    @State private var phase = Phase.checking

    var body: some View {
        Group {
            switch phase {
            case .checking:
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(CuratrColor.background)
            case .paywall(let limit):
                PaywallView(reason: .listLimit(limit)) { phase = .creating }
            case .creating:
                CreateListFlowView(
                    repository: repository,
                    prefill: start.starter.map(ListPrefill.init(starter:)),
                    describesFirst: start.describesFirst,
                    onSaved: onSaved
                )
            }
        }
        .task {
            guard phase == .checking else { return }
            if let allowance = try? await curatrPro.listAllowance(), allowance.isAtLimit {
                phase = .paywall(limit: allowance.limit)
            } else {
                phase = .creating
            }
        }
    }
}
