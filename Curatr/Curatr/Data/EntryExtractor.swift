import Foundation

/// The boundary between a Voice Entry transcript and a proposed `EntryDraft`. This ticket defines
/// the contract only — the real conformance (the Claude Haiku 4.5 call via the Curatr backend's
/// extraction Edge Function, per #18) is separate, follow-up work.
protocol EntryExtractor: Sendable {
    /// Maps `transcript` onto `schema`, proposing a value for each Field it can fill. A Field
    /// genuinely not mentioned comes back with no value, exactly as if the user had typed nothing.
    ///
    /// `alreadyFilled` is the Entry as it stands before this recording, for a follow-up ("Add
    /// more"): extraction leaves what it holds blank unless the transcript changes it, and the
    /// caller merges the proposal over it (`EntryDraft.merging(voiceProposal:)`).
    ///
    /// `writingStyle` is the List's, whoever is speaking. It only changes how Text Fields are worded,
    /// and on Written up a remark added to a filled Text Field comes back as the whole Field rewritten.
    func extract(
        transcript: String,
        schema: SchemaDraft,
        alreadyFilled: EntryDraft?,
        writingStyle: WritingStyle
    ) async throws -> EntryDraft
}

extension EntryExtractor {
    func extract(transcript: String, schema: SchemaDraft, alreadyFilled: EntryDraft? = nil) async throws -> EntryDraft {
        try await extract(transcript: transcript, schema: schema, alreadyFilled: alreadyFilled, writingStyle: .justTheFacts)
    }
}
