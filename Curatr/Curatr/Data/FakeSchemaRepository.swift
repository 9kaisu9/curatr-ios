import Foundation

/// A fake `SchemaRepository` conformance: no network, no backend. Records what it was passed so
/// tests can assert on it, and lets the builder UI run end-to-end before a real backend exists.
actor FakeSchemaRepository: SchemaRepository {
    private(set) var createdLists: [(list: ListDetails, schema: SchemaDraft)] = []
    private(set) var savedSchemas: [(schema: SchemaDraft, listID: ListID)] = []
    private(set) var savedListDetails: [(details: ListDetails, listID: ListID)] = []
    private(set) var regeneratedShareLinks: [ListID] = []
    private(set) var deletedListIDs: [ListID] = []
    private var schemasByListID: [ListID: SchemaDraft]
    private var listDetailsByListID: [ListID: ListDetails]
    /// `loadOwnedLists`'s order, newest first: a created List goes to the front.
    private var ownedListIDs: [ListID]
    /// When set, `save` throws this instead of recording — lets a test exercise a Schema-save
    /// failure independently of `saveListDetails` (ADR-0008: the two update paths are independent).
    var saveError: Error?
    /// When set, `saveListDetails` throws this instead of recording — the `saveError` counterpart
    /// for a List-identity-save failure.
    var saveListDetailsError: Error?

    /// - Parameters:
    ///   - schemasByListID: what `load` returns for a given List id — the stand-in for a real
    ///     backend fetch. Empty by default; pass a seeded fixture (see `EditListFixtures`) to
    ///     drive the edit flow.
    ///   - listDetailsByListID: what `loadListDetails` returns for a given List id, kept separate
    ///     from `schemasByListID` per ADR-0008.
    ///   - saveError: seeds `save`'s failure for a test; nil (never fails) by default.
    ///   - saveListDetailsError: seeds `saveListDetails`'s failure for a test; nil by default.
    init(
        schemasByListID: [ListID: SchemaDraft] = [:],
        listDetailsByListID: [ListID: ListDetails] = [:],
        saveError: Error? = nil,
        saveListDetailsError: Error? = nil
    ) {
        self.schemasByListID = schemasByListID
        self.listDetailsByListID = listDetailsByListID
        // A dictionary has no order of its own, so seeded Lists are put in Name order — fixed,
        // at least, rather than shuffled per launch. Only created ones are truly newest-first.
        ownedListIDs = listDetailsByListID.sorted { $0.value.name < $1.value.name }.map(\.key)
        self.saveError = saveError
        self.saveListDetailsError = saveListDetailsError
    }

    func create(list: ListDetails, schema: SchemaDraft) async throws -> ListID {
        let id = ListID()
        createdLists.append((list, schema))
        schemasByListID[id] = schema
        listDetailsByListID[id] = list
        ownedListIDs.insert(id, at: 0)
        return id
    }

    func save(schema: SchemaDraft, for listID: ListID) async throws {
        if let saveError {
            throw saveError
        }
        savedSchemas.append((schema, listID))
        if schemasByListID[listID] != nil {
            schemasByListID[listID] = schema
        }
    }

    func load(listID: ListID) async throws -> SchemaDraft {
        guard let schema = schemasByListID[listID] else {
            throw SchemaRepositoryError.listNotFound
        }
        return schema
    }

    func loadListDetails(listID: ListID) async throws -> ListDetails {
        guard let details = listDetailsByListID[listID] else {
            throw SchemaRepositoryError.listNotFound
        }
        return details
    }

    func saveListDetails(_ details: ListDetails, for listID: ListID) async throws {
        if let saveListDetailsError {
            throw saveListDetailsError
        }
        savedListDetails.append((details, listID))
        // Only a List this fake knows about: an unknown id records but adds nothing to
        // `loadOwnedLists`, as an unowned id updates no row in the real conformance.
        if listDetailsByListID[listID] != nil {
            listDetailsByListID[listID] = details
        }
    }

    func regenerateShareLink(for listID: ListID) async throws {
        guard let details = listDetailsByListID[listID] else {
            throw SchemaRepositoryError.listNotFound
        }
        guard details.visibility == .public else {
            throw SchemaRepositoryError.saveFailed
        }
        regeneratedShareLinks.append(listID)
    }

    func delete(listID: ListID) async throws {
        guard listDetailsByListID.removeValue(forKey: listID) != nil else {
            throw SchemaRepositoryError.listNotFound
        }
        schemasByListID[listID] = nil
        ownedListIDs.removeAll { $0 == listID }
        deletedListIDs.append(listID)
    }

    func loadOwnedLists() async throws -> [ListSummary] {
        ownedListIDs.compactMap { id in
            listDetailsByListID[id].map { ListSummary(id: id, details: $0) }
        }
    }
}
