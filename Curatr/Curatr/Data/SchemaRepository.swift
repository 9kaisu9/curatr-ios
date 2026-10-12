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

    /// Replaces a Public List's Share Link token, revoking it for everyone holding the old one at
    /// once — the owner's only way to cut off a link they've handed out (ADR-0004). Like Visibility,
    /// part of List identity rather than Schema (ADR-0008). Throws `.listNotFound` for another
    /// Account's List, and `.saveFailed` for a Private one, which has no Share Link to regenerate.
    func regenerateShareLink(for listID: ListID) async throws

    /// Deletes one of the signed-in Account's Lists outright — its Entries, Fields, Photos, grants
    /// and Share Link with it. Anyone Watching it, or holding a grant on it, keeps a dead tile
    /// (CONTEXT.md, Watch). Throws `.listNotFound` for another Account's List, or one already gone.
    func delete(listID: ListID) async throws

    /// Every List the signed-in Account owns, newest first — what home and the List browser show. Owned
    /// only: Watched Lists join this once Watch exists (#88).
    func loadOwnedLists() async throws -> [ListSummary]
}
