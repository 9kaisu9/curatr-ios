import Foundation

/// Where each List's sort, filters and search are remembered between opens (#22): on this device
/// only, never synced through the backend — it's a viewing preference for one List, not List data.
struct EntryQueryStore {
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// What `listID` was last left showing; nothing applied when it never was, or when what was
    /// stored can no longer be read.
    func query(for listID: ListID) -> EntryQuery {
        guard let data = defaults.data(forKey: key(for: listID)),
            let query = try? JSONDecoder().decode(EntryQuery.self, from: data)
        else { return EntryQuery() }
        return query
    }

    func save(_ query: EntryQuery, for listID: ListID) {
        guard query != EntryQuery(), let data = try? JSONEncoder().encode(query) else {
            defaults.removeObject(forKey: key(for: listID))
            return
        }
        defaults.set(data, forKey: key(for: listID))
    }

    private func key(for listID: ListID) -> String {
        "entryQuery.\(listID.rawValue.uuidString)"
    }
}
