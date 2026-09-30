import Foundation

/// The boundary between a `SchemaDraft` and wherever Schemas actually live. Two conformances:
/// `SupabaseSchemaRepository` against Postgres, and `FakeSchemaRepository` for tests and the
/// Simulator builds that have no backend.
protocol SchemaRepository: Sendable {
    /// Creates a brand-new List with this Schema and returns its id.
    func create(list: ListDetails, schema: SchemaDraft) async throws -> ListID

    /// Saves changes to an existing List's Schema.
    func save(schema: SchemaDraft, for listID: ListID) async throws

    /// Loads an existing List's Schema, pre-filled with its Fields', Options' and Rating's
    /// current state — including the load-time-only metadata (`hasValues`, `inUse`,
    /// `missingCount`) a real conformance would compute from that List's Entries.
    func load(listID: ListID) async throws -> SchemaDraft

    /// Loads an existing List's identity — Name, description, icon and Visibility. Kept separate
    /// from `load`/`save` (Schema) per ADR-0008: the two concepts update independently.
    func loadListDetails(listID: ListID) async throws -> ListDetails

    /// Saves changes to an existing List's identity, independent of anything Schema-related.
    func saveListDetails(_ details: ListDetails, for listID: ListID) async throws
}

/// Errors a `SchemaRepository` conformance can throw. Reported to the owner through
/// `error.localizedDescription`, which is why this conforms to `LocalizedError` below — the
/// create- and edit-List flows show that string verbatim in their alerts.
enum SchemaRepositoryError: Error, Equatable, Sendable {
    /// Asked for a List id there is no List for — or one belonging to another Account, which the
    /// backend deliberately answers identically (see `schema_rpcs`' migration on 'CT002'), so a
    /// probe learns nothing from the difference.
    case listNotFound
    /// A create or save didn't land: a dropped connection, a 5xx, a rejected write.
    case saveFailed
    /// A load didn't come back, or came back in a shape this app can't read.
    case loadFailed
}

extension SchemaRepositoryError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .listNotFound:
            "That List no longer exists."
        case .saveFailed:
            "Couldn't save this List. Check your connection and try again."
        case .loadFailed:
            "Couldn't load this List. Check your connection and try again."
        }
    }
}
