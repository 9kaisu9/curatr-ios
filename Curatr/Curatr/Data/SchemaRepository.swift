import Foundation

/// The boundary between a `SchemaDraft` and wherever Schemas actually live. This ticket defines
/// the contract only — the real Supabase-backed conformance is separate, follow-up work.
protocol SchemaRepository: Sendable {
    /// Creates a brand-new List with this Schema and returns its id.
    func create(list: NewList, schema: SchemaDraft) async throws -> ListID

    /// Saves changes to an existing List's Schema.
    func save(schema: SchemaDraft, for listID: ListID) async throws
}
