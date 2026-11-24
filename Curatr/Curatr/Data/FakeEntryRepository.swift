import Foundation

/// A fake `EntryRepository` conformance: no network, no backend. Keeps what it is given in memory,
/// so the Entry list and Entry screen behave in the Simulator as they would against the real one,
/// and records each save so tests can assert on it.
actor FakeEntryRepository: EntryRepository {
    private(set) var savedEntries: [(entry: EntryDraft, listID: ListID)] = []
    /// When set, `save` throws this instead of recording.
    var saveError: Error?
    /// When set, `load` throws this instead of returning.
    var loadError: Error?
    /// When set, `setFavorite` throws this instead of storing the mark.
    var setFavoriteError: Error?
    /// What `spreadsheetImportRoom` answers, and the most `importEntries` takes.
    var spreadsheetImportRoom: Int
    /// Live Entries per List, newest first.
    private var entriesByListID: [ListID: [Entry]]
    /// Every live Entry, most recently added or changed first — what `updated_at` orders by for real.
    private var recentEntryIDs: [EntryID]

    init(
        entriesByListID: [ListID: [Entry]] = [:],
        saveError: Error? = nil,
        loadError: Error? = nil,
        setFavoriteError: Error? = nil,
        spreadsheetImportRoom: Int = 10_000
    ) {
        self.spreadsheetImportRoom = spreadsheetImportRoom
        self.entriesByListID = entriesByListID
        self.saveError = saveError
        self.loadError = loadError
        self.setFavoriteError = setFavoriteError
        recentEntryIDs = entriesByListID.values.flatMap { $0.map(\.id) }
    }

    func save(entry: EntryDraft, to listID: ListID) async throws -> EntryID {
        if let saveError {
            throw saveError
        }
        savedEntries.append((entry, listID))
        // A retried save of the same draft is a no-op, as `save_entry` makes it.
        if (try? locate(EntryID(rawValue: entry.id))) == nil {
            var saved = Entry(draft: entry)
            saved.addedAt = Date()
            entriesByListID[listID, default: []].insert(saved, at: 0)
            recentEntryIDs.insert(EntryID(rawValue: entry.id), at: 0)
        }
        return EntryID(rawValue: entry.id)
    }

    func load(listID: ListID) async throws -> [Entry] {
        if let loadError {
            throw loadError
        }
        return entriesByListID[listID] ?? []
    }

    func loadRecent(limit: Int) async throws -> [RecentEntry] {
        if let loadError {
            throw loadError
        }
        return recentEntryIDs.prefix(limit).compactMap { entryID in
            guard let (listID, index) = try? locate(entryID) else { return nil }
            return RecentEntry(listID: listID, entry: entriesByListID[listID]![index])
        }
    }

    func update(entry draft: EntryDraft) async throws {
        let (listID, index) = try locate(EntryID(rawValue: draft.id))
        entriesByListID[listID]![index] = entriesByListID[listID]![index].updated(with: draft)
        recentEntryIDs.removeAll { $0.rawValue == draft.id }
        recentEntryIDs.insert(EntryID(rawValue: draft.id), at: 0)
    }

    func setFavorite(entryID: EntryID, isFavorite: Bool) async throws {
        if let setFavoriteError {
            throw setFavoriteError
        }
        let (listID, index) = try locate(entryID)
        entriesByListID[listID]![index].isFavorite = isFavorite
    }

    func delete(entryID: EntryID) async throws {
        let (listID, index) = try locate(entryID)
        entriesByListID[listID]!.remove(at: index)
        recentEntryIDs.removeAll { $0 == entryID }
    }

    private func locate(_ entryID: EntryID) throws -> (ListID, Int) {
        for (listID, entries) in entriesByListID {
            if let index = entries.firstIndex(where: { $0.id == entryID }) {
                return (listID, index)
            }
        }
        throw EntryRepositoryError.entryNotFound
    }

    func spreadsheetImportRoom(listID: ListID) async throws -> Int {
        spreadsheetImportRoom
    }

    func importEntries(_ drafts: [EntryDraft], to listID: ListID) async throws -> [EntryID] {
        if let saveError {
            throw saveError
        }
        guard drafts.count <= spreadsheetImportRoom else { throw EntryRepositoryError.entryCapReached }
        var ids: [EntryID] = []
        for draft in drafts {
            ids.append(try await save(entry: draft, to: listID))
        }
        return ids
    }

    func undoImport(_ entryIDs: [EntryID], from listID: ListID) async throws {
        entriesByListID[listID]?.removeAll { entryIDs.contains($0.id) }
        recentEntryIDs.removeAll { entryIDs.contains($0) }
    }
}
