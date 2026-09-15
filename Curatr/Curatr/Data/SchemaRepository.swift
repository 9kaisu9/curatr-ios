import Foundation

/// The boundary between a `SchemaDraft` and wherever Schemas actually live. This ticket defines
/// the contract only — the real Supabase-backed conformance is separate, follow-up work.
protocol SchemaRepository: Sendable {
    /// Creates a brand-new List with this Schema and returns its id.
    func create(list: NewList, schema: SchemaDraft) async throws -> ListID

    /// Saves changes to an existing List's Schema.
    func save(schema: SchemaDraft, for listID: ListID) async throws

    /// Loads an existing List's Schema, pre-filled with its Fields', Options' and Rating's
    /// current state — including the load-time-only metadata (`hasValues`, `inUse`,
    /// `missingCount`) a real conformance would compute from that List's Entries.
    func load(listID: ListID) async throws -> SchemaDraft
}

/// Errors a `SchemaRepository` conformance can throw.
enum SchemaRepositoryError: Error {
    /// `load` was asked for a List id it has no Schema for.
    case listNotFound
}
