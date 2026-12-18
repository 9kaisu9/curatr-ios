import AppIntents

/// A List as Siri and Shortcuts know it: by name, and by whose it is when it isn't the Account's own.
struct ListEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "List"
    static let defaultQuery = ListEntityQuery()

    let id: UUID
    let name: String
    let ownerName: String?

    init(_ list: ListSummary) {
        id = list.id.rawValue
        name = list.details.name
        ownerName = list.owner?.name
    }

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: ownerName.map { "\($0)" })
    }
}

/// Finds Lists for Siri, only ever among those the Account can add to (`EditableLists`). Signed out,
/// there are none.
struct ListEntityQuery: EntityStringQuery {
    func entities(for identifiers: [UUID]) async throws -> [ListEntity] {
        try await lists().all.filter { identifiers.contains($0.id.rawValue) }.map(ListEntity.init)
    }

    func entities(matching string: String) async throws -> [ListEntity] {
        try await lists().matching(string).map(ListEntity.init)
    }

    func suggestedEntities() async throws -> [ListEntity] {
        try await lists().all.map(ListEntity.init)
    }

    private func lists() async throws -> EditableLists {
        guard let backend = await AppSession.shared.siriBackend() else { return EditableLists(owned: [], watched: []) }
        return try await backend.editableLists()
    }
}
