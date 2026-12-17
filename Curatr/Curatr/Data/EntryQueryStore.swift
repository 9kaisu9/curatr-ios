import Foundation

/// Where each List's sort, filters and search are remembered between opens (#22), whether it was
/// last shown as a list or a map (#157), and Recent Entries' own sort and filters (#300): on this
/// device only, never synced through the backend — they're viewing preferences, not List data.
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

    /// What Recent Entries was last left showing; nothing applied when it never was, or when what
    /// was stored can no longer be read.
    func recentQuery() -> RecentEntryQuery {
        guard let data = defaults.data(forKey: Self.recentKey),
            let query = try? JSONDecoder().decode(RecentEntryQuery.self, from: data)
        else { return RecentEntryQuery() }
        return query
    }

    func saveRecent(_ query: RecentEntryQuery) {
        guard query != RecentEntryQuery(), let data = try? JSONEncoder().encode(query) else {
            defaults.removeObject(forKey: Self.recentKey)
            return
        }
        defaults.set(data, forKey: Self.recentKey)
    }

    private static let recentKey = "recentEntryQuery"

    /// How `listID` was last shown; as a list when it never was a map.
    func mode(for listID: ListID) -> ListEntriesMode {
        defaults.string(forKey: modeKey(for: listID)).flatMap(ListEntriesMode.init(rawValue:)) ?? .list
    }

    func save(_ mode: ListEntriesMode, for listID: ListID) {
        if mode == .list {
            defaults.removeObject(forKey: modeKey(for: listID))
        } else {
            defaults.set(mode.rawValue, forKey: modeKey(for: listID))
        }
    }

    private func key(for listID: ListID) -> String {
        "entryQuery.\(listID.rawValue.uuidString)"
    }

    private func modeKey(for listID: ListID) -> String {
        "entryMode.\(listID.rawValue.uuidString)"
    }
}

/// Whether a List's Entries are shown as a list or as pins on a map. Only a List that uses Places
/// can be a map.
enum ListEntriesMode: String, Sendable {
    case list
    case map
}
