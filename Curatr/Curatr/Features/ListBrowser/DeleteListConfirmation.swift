import SwiftUI

extension View {
    /// Asks before deleting `list` while it's set, deletes on confirm, and calls `onDeleted` once
    /// the List is gone. Cancel deletes nothing. Shared by every place an owner can delete a List —
    /// a card's context menu on home and in the List browser, and Edit List.
    func deleteListConfirmation(
        _ list: Binding<ListSummary?>,
        repository: SchemaRepository,
        onDeleted: @escaping () -> Void
    ) -> some View {
        modifier(DeleteListConfirmation(list: list, repository: repository, onDeleted: onDeleted))
    }
}

private struct DeleteListConfirmation: ViewModifier {
    @Binding var list: ListSummary?
    let repository: SchemaRepository
    let onDeleted: () -> Void

    @State private var errorMessage: String?

    func body(content: Content) -> some View {
        content
            .confirmationDialog(
                "Delete \u{201C}\(list?.details.name ?? "")\u{201D}?",
                isPresented: Binding(get: { list != nil }, set: { if !$0 { list = nil } }),
                titleVisibility: .visible,
                presenting: list
            ) { list in
                Button("Delete List", role: .destructive) { delete(list) }
            } message: { _ in
                Text("Its Entries and Photos are deleted with it, and anyone it's shared with or who Watches it loses it too. This can't be undone.")
            }
            .alert(
                "Couldn't delete",
                isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
            ) {
                Button("OK", role: .cancel) { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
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
