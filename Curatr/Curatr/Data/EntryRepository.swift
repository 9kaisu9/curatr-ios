import Foundation

/// The boundary between Entries and wherever they actually live. Two conformances:
/// `SupabaseEntryRepository` against Postgres, and `FakeEntryRepository` for tests and the
/// Simulator builds that have no backend.
protocol EntryRepository: Sendable {
    /// Saves a brand-new Entry to a List and returns its id.
    func save(entry: EntryDraft, to listID: ListID) async throws -> EntryID

    /// Every Entry in a List that hasn't been deleted, newest first, each holding its values for
    /// the List's live Fields only — a deleted Field's values disappear from every view.
    func load(listID: ListID) async throws -> [Entry]

    /// The Entries the signed-in Account most recently added or changed, across every List it owns,
    /// most recent first and at most `limit` of them — home's Recent Entries — among those that meet
    /// `criteria`, which narrows before the limit applies (#300).
    func loadRecent(limit: Int, criteria: RecentEntryCriteria) async throws -> [RecentEntry]

    /// Saves an edit of an existing Entry: its Name, Rating, and the value of every Field the draft
    /// carries. A value for a Field the draft doesn't carry is left as stored. Throws
    /// `EntryRepositoryError.entryNotFound` for an Entry that doesn't exist, is deleted, or belongs
    /// to a List this Account can't edit.
    func update(entry: EntryDraft) async throws

    /// Marks or unmarks an Entry as a Favorite (#192), the one-tap toggle while viewing it. Not an
    /// edit: nothing else about the Entry changes, its Fields needn't be valid, and it keeps its place
    /// in Recent Entries. Throws `EntryRepositoryError.entryNotFound`, as `update(entry:)` does, for an
    /// Entry that doesn't exist, is deleted, or belongs to a List this Account can't edit.
    func setFavorite(entryID: EntryID, isFavorite: Bool) async throws

    /// Soft-deletes an Entry: it leaves every view, but its row is kept. Throws
    /// `EntryRepositoryError.entryNotFound` for an Entry this Account can't reach.
    func delete(entryID: EntryID) async throws

    /// How many more Entries the List's owner may hold before the Entry ceiling, for Spreadsheet
    /// Import to refuse a file that won't fit before saving anything. Throws
    /// `EntryRepositoryError.spreadsheetImportNotAllowed` unless this Account owns the List and has
    /// Curatr Pro.
    func spreadsheetImportRoom(listID: ListID) async throws -> Int

    /// Spreadsheet Import's save: every draft as a new Entry, all or nothing, returning their ids.
    /// A file past the Entry ceiling is refused whole with `EntryRepositoryError.entryCapReached`;
    /// one this Account may not import, with `.spreadsheetImportNotAllowed`.
    func importEntries(_ drafts: [EntryDraft], to listID: ListID) async throws -> [EntryID]

    /// Undo Import: removes exactly `entryIDs` from the List, and nothing else. The owner's alone.
    func undoImport(_ entryIDs: [EntryID], from listID: ListID) async throws
}

extension EntryRepository {
    /// The Account's most recently added or changed Entries, narrowed by nothing.
    func loadRecent(limit: Int) async throws -> [RecentEntry] {
        try await loadRecent(limit: limit, criteria: RecentEntryCriteria())
    }
}
