import SwiftUI

extension View {
    /// Asks before giving up `list` while it's set — Leave List for one reached through a grant,
    /// Stop Watching for one reached through its Share Link — gives it up on confirm, and calls
    /// `onLeft` once it's gone. Cancel changes nothing. Shared by home and the List browser, where a
    /// Watched List's card offers it, and the List's own screen, whose "⋯" does.
    func leaveListConfirmation(
        _ list: Binding<ListSummary?>,
        repository: SharingRepository,
        onLeft: @escaping () -> Void
    ) -> some View {
        modifier(LeaveListConfirmation(list: list, repository: repository, onLeft: onLeft))
    }
}

extension ListDeparture {
    var title: String {
        switch self {
        case .leave: "Leave List"
        case .stopWatching: "Stop Watching"
        }
    }

    var systemImage: String {
        switch self {
        case .leave: "rectangle.portrait.and.arrow.right"
        case .stopWatching: "eye.slash"
        }
    }

    /// The confirmation's question: "Leave List “Restaurants”?".
    func confirmationTitle(listName: String) -> String {
        "\(title) \u{201C}\(listName)\u{201D}?"
    }

    /// What giving the List up costs: an invite is used up, a Share Link isn't.
    var consequence: String {
        switch self {
        case .leave: "You lose access to this List and leave its owner's People. Coming back takes a new invite."
        case .stopWatching: "It leaves your Lists. You can Watch it again from its Share Link."
        }
    }
}

private struct LeaveListConfirmation: ViewModifier {
    @Binding var list: ListSummary?
    let repository: SharingRepository
    let onLeft: () -> Void

    @State private var errorMessage: String?

    func body(content: Content) -> some View {
        content
            .curatrActionSheet(
                presenting: $list,
                title: { list in list.access.departure?.confirmationTitle(listName: list.details.name) ?? "" },
                message: { list in list.access.departure?.consequence },
                actions: { list in
                    list.access.departure.map { departure in
                        [CuratrDialogAction(departure.title, role: .destructive) { leave(list) }]
                    } ?? []
                }
            )
            .curatrErrorDialog("Couldn't leave", message: $errorMessage)
    }

    private func leave(_ list: ListSummary) {
        Task {
            do {
                try await repository.leave(list.id)
            } catch {
                errorMessage = error.localizedDescription
                return
            }
            onLeft()
        }
    }
}
