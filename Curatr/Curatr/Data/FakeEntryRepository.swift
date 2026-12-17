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
    /// When each Entry was last added or changed here, for a When filter on Recent Entries. A seeded
    /// Entry counts as changed when it was added, or never.
    private var changedAt: [EntryID: Date] = [:]
    /// Entries changed since they were added here.
    private var editedEntryIDs: Set<EntryID> = []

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
            changedAt[saved.id] = saved.addedAt
        }
        return EntryID(rawValue: entry.id)
    }

    func load(listID: ListID) async throws -> [Entry] {
        if let loadError {
            throw loadError
        }
        return entriesByListID[listID] ?? []
    }

    /// As `load_recent_entries` narrows, save that a Rating range can't tell a List with Ratings off
    /// from one with them on, so it reads every Entry's Rating.
    func loadRecent(limit: Int, criteria: RecentEntryCriteria) async throws -> [RecentEntry] {
        if let loadError {
            throw loadError
        }
        let recent = recentEntryIDs.compactMap { entryID -> RecentEntry? in
            guard let (listID, index) = try? locate(entryID) else { return nil }
            return RecentEntry(listID: listID, entry: entriesByListID[listID]![index])
        }
        return Array(recent.filter { meets(criteria, $0) }.prefix(limit))
    }

    private func meets(_ criteria: RecentEntryCriteria, _ recent: RecentEntry) -> Bool {
        let entry = recent.entry
        if let listIDs = criteria.listIDs, !listIDs.contains(recent.listID) { return false }
        if criteria.favoritesOnly, !entry.isFavorite { return false }
        if let since = criteria.changedSince, (changedAt[entry.id] ?? entry.addedAt ?? .distantPast) < since { return false }
        if let change = criteria.change, (change == .changed) != editedEntryIDs.contains(entry.id) { return false }
        if criteria.ratingMin != nil || criteria.ratingMax != nil {
            guard let rating = entry.rating,
                criteria.ratingMin.map({ rating >= $0 }) ?? true,
                criteria.ratingMax.map({ rating <= $0 }) ?? true
            else { return false }
        }
        return true
    }

    func update(entry draft: EntryDraft) async throws {
        let (listID, index) = try locate(EntryID(rawValue: draft.id))
        entriesByListID[listID]![index] = entriesByListID[listID]![index].updated(with: draft)
        recentEntryIDs.removeAll { $0.rawValue == draft.id }
        recentEntryIDs.insert(EntryID(rawValue: draft.id), at: 0)
        changedAt[EntryID(rawValue: draft.id)] = Date()
        editedEntryIDs.insert(EntryID(rawValue: draft.id))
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
