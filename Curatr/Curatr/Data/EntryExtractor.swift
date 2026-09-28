import Foundation

/// The boundary between a Voice Entry transcript and a proposed `EntryDraft`. This ticket defines
/// the contract only — the real conformance (the Claude Haiku 4.5 call via the Curatr backend's
/// extraction Edge Function, per #18) is separate, follow-up work.
protocol EntryExtractor: Sendable {
    /// Maps `transcript` onto `schema`, proposing a value for each Field it can fill. A Field
    /// genuinely not mentioned comes back with no value, exactly as if the user had typed nothing.
    func extract(transcript: String, schema: SchemaDraft) async throws -> EntryDraft
}
