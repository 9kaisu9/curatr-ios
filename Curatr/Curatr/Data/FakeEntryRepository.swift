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
    /// Live Entries per List, newest first.
    private var entriesByListID: [ListID: [Entry]]

    init(entriesByListID: [ListID: [Entry]] = [:], saveError: Error? = nil, loadError: Error? = nil) {
        self.entriesByListID = entriesByListID
        self.saveError = saveError
        self.loadError = loadError
    }

    func save(entry: EntryDraft, to listID: ListID) async throws -> EntryID {
        if let saveError {
            throw saveError
        }
        savedEntries.append((entry, listID))
        // A retried save of the same draft is a no-op, as `save_entry` makes it.
        if (try? locate(EntryID(rawValue: entry.id))) == nil {
            entriesByListID[listID, default: []].insert(Entry(draft: entry), at: 0)
        }
        return EntryID(rawValue: entry.id)
    }

    func load(listID: ListID) async throws -> [Entry] {
        if let loadError {
            throw loadError
        }
        return entriesByListID[listID] ?? []
    }

    func update(entry draft: EntryDraft) async throws {
        let (listID, index) = try locate(EntryID(rawValue: draft.id))
        entriesByListID[listID]![index] = entriesByListID[listID]![index].updated(with: draft)
    }

    func delete(entryID: EntryID) async throws {
        let (listID, index) = try locate(entryID)
        entriesByListID[listID]!.remove(at: index)
    }

    private func locate(_ entryID: EntryID) throws -> (ListID, Int) {
        for (listID, entries) in entriesByListID {
            if let index = entries.firstIndex(where: { $0.id == entryID }) {
                return (listID, index)
            }
        }
        throw EntryRepositoryError.entryNotFound
    }
}
