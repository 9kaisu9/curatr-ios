import Foundation

/// The Lists the Account may add Entries to — its own, and any it holds an edit grant on — which are
/// the only ones Siri offers or accepts (#234).
struct EditableLists: Equatable, Sendable {
    let all: [ListSummary]

    init(owned: [ListSummary], watched: [WatchedList]) {
        all = owned + watched.compactMap { watched in
            guard case let .available(list) = watched, list.access.canEditEntries else { return nil }
            return list
        }
    }

    /// The Lists `spoken` may mean, whatever its case or accents: those named exactly that, or
    /// failing any, those whose Name has it in it. More than one leaves Siri to ask which.
    func matching(_ spoken: String) -> [ListSummary] {
        let spoken = Self.comparable(spoken)
        guard !spoken.isEmpty else { return [] }
        let exact = all.filter { Self.comparable($0.details.name) == spoken }
        return exact.isEmpty ? all.filter { Self.comparable($0.details.name).contains(spoken) } : exact
    }

    private static func comparable(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: .current)
    }
}
