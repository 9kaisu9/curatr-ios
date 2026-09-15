import Foundation

/// A fake `SchemaRepository` conformance: no network, no backend. Records what it was passed so
/// tests can assert on it, and lets the builder UI run end-to-end before a real backend exists.
actor FakeSchemaRepository: SchemaRepository {
    private(set) var createdLists: [(list: NewList, schema: SchemaDraft)] = []
    private(set) var savedSchemas: [(schema: SchemaDraft, listID: ListID)] = []
    private var schemasByListID: [ListID: SchemaDraft]

    /// - Parameter schemasByListID: what `load` returns for a given List id — the stand-in for a
    ///   real backend fetch. Empty by default; pass a seeded fixture (see `SchemaFixtures`) to
    ///   drive the edit flow.
    init(schemasByListID: [ListID: SchemaDraft] = [:]) {
        self.schemasByListID = schemasByListID
    }

    func create(list: NewList, schema: SchemaDraft) async throws -> ListID {
        let id = ListID()
        createdLists.append((list, schema))
        return id
    }

    func save(schema: SchemaDraft, for listID: ListID) async throws {
        savedSchemas.append((schema, listID))
    }

    func load(listID: ListID) async throws -> SchemaDraft {
        guard let schema = schemasByListID[listID] else {
            throw SchemaRepositoryError.listNotFound
        }
        return schema
    }
}
