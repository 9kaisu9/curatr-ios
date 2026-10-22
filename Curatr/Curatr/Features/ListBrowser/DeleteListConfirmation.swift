import SwiftUI

extension View {
    /// Asks before deleting `list` while it's set, deletes on confirm, and calls `onDeleted` once
    /// the List is gone. Cancel deletes nothing. Shared by every place an owner can delete a List —
    /// a card's menu on home and in the List browser, and Edit List.
    func deleteListConfirmation(
        _ list: Binding<ListSummary?>,
        repository: SchemaRepository,
        onDeleted: @escaping () -> Void
    ) -> some View {
        modifier(DeleteListConfirmation(list: list, repository: repository, onDeleted: onDeleted))
    }
}

/// What the delete confirmation says, word for word.
enum DeleteListWording {
    static func title(listName: String) -> String {
        "Delete \u{201C}\(listName)\u{201D}?"
    }

    static let confirm = "Delete List"

    static let message =
        "Its Entries and Photos are deleted with it, and anyone it's shared with or who Watches it loses it too. This can't be undone."
}

private struct DeleteListConfirmation: ViewModifier {
    @Binding var list: ListSummary?
    let repository: SchemaRepository
    let onDeleted: () -> Void

    @State private var errorMessage: String?

    func body(content: Content) -> some View {
        content
            .curatrActionSheet(
                presenting: $list,
                title: { DeleteListWording.title(listName: $0.details.name) },
                message: { _ in DeleteListWording.message },
                actions: { list in
                    [CuratrDialogAction(DeleteListWording.confirm, role: .destructive) { delete(list) }]
                }
            )
            .curatrErrorDialog("Couldn't delete", message: $errorMessage)
    }

    /// A List already gone counts as deleted — a retry after a delete whose answer was lost.
    private func delete(_ list: ListSummary) {
        Task {
            do {
                try await repository.delete(listID: list.id)
            } catch SchemaRepositoryError.listNotFound {
                // Already gone.
            } catch {
                errorMessage = error.localizedDescription
                return
            }
            onDeleted()
        }
    }
}
