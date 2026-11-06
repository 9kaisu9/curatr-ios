import Foundation

/// The one-tap Favorite (CONTEXT.md, Favorite) as it's saved wherever it's tapped while viewing — the
/// Entry's screen, and its card on the List's map. A tap shows at once, then saves on its own, apart
/// from any edit, after any earlier tap's save, so the last tap is what's stored. A failed save puts
/// the mark back — unless another tap has changed it since — and says why.
@MainActor
final class FavoriteSaves {
    private let repository: EntryRepository
    private var last: Task<Void, Never>?

    init(repository: EntryRepository) {
        self.repository = repository
    }

    /// Shows `isFavorite` through `write` now and saves it, then says which way it went. `read` is
    /// the mark as shown when the save comes back, so a failure only undoes a mark nobody has changed
    /// since.
    @discardableResult
    func set(
        _ isFavorite: Bool,
        entryID: EntryID,
        read: @escaping () -> Bool?,
        write: @escaping (Bool) -> Void,
        onSaved: @escaping () -> Void = {},
        onFailure: @escaping (Error) -> Void
    ) -> Task<Void, Never> {
        write(isFavorite)
        let earlier = last
        let repository = repository
        let save = Task {
            await earlier?.value
            do {
                try await repository.setFavorite(entryID: entryID, isFavorite: isFavorite)
                onSaved()
            } catch {
                if read() == isFavorite {
                    write(!isFavorite)
                }
                onFailure(error)
            }
        }
        last = save
        return save
    }
}
