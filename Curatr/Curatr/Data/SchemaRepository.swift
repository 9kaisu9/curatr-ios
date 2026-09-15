import Foundation

/// The boundary between a `SchemaDraft` and wherever Schemas actually live. This ticket defines
/// the contract only — the real Supabase-backed conformance is separate, follow-up work.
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

/// Errors a `SchemaRepository` conformance can throw.
enum SchemaRepositoryError: Error {
    /// `load` was asked for a List id it has no Schema for.
    case listNotFound
}
