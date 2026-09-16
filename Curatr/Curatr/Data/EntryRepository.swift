import Foundation

/// The boundary between an `EntryDraft` and wherever Entries actually live. This ticket defines
/// the contract only — the real Supabase-backed conformance (the `entry`/`field_value` INSERTs per
/// ADR-0001) is separate, follow-up work.
protocol EntryRepository: Sendable {
    /// Saves a brand-new Entry to a List and returns its id.
    func save(entry: EntryDraft, to listID: ListID) async throws -> EntryID
}
