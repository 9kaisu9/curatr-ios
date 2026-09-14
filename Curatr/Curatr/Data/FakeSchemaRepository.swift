import Foundation

/// A fake `SchemaRepository` conformance: no network, no backend. Records what it was passed so
/// tests can assert on it, and lets the builder UI run end-to-end before a real backend exists.
actor FakeSchemaRepository: SchemaRepository {
    private(set) var createdLists: [(list: NewList, schema: SchemaDraft)] = []
    private(set) var savedSchemas: [(schema: SchemaDraft, listID: ListID)] = []

    func create(list: NewList, schema: SchemaDraft) async throws -> ListID {
        let id = ListID()
        createdLists.append((list, schema))
        return id
    }

    func save(schema: SchemaDraft, for listID: ListID) async throws {
        savedSchemas.append((schema, listID))
    }
}
