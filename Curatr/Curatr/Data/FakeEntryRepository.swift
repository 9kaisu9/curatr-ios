import Foundation

/// A fake `EntryRepository` conformance: no network, no backend. Records what it was passed so
/// tests can assert on it, and lets the Add Entry UI run end-to-end before a real backend exists.
actor FakeEntryRepository: EntryRepository {
    private(set) var savedEntries: [(entry: EntryDraft, listID: ListID)] = []
    /// When set, `save` throws this instead of recording.
    var saveError: Error?

    init(saveError: Error? = nil) {
        self.saveError = saveError
    }

    func save(entry: EntryDraft, to listID: ListID) async throws -> EntryID {
        if let saveError {
            throw saveError
        }
        savedEntries.append((entry, listID))
        return EntryID()
    }
}
