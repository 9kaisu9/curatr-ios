import Foundation

/// A fake `EntryExtractor` conformance: no network, no model call. Scripted with a queue of
/// results so a test can drive deterministic proposals (including ones with Fields left `nil`)
/// independent of any real extraction call.
actor FakeEntryExtractor: EntryExtractor {
    private(set) var receivedTranscripts: [(transcript: String, schema: SchemaDraft)] = []
    /// What each `extract` call was told was already filled, in call order.
    private(set) var receivedAlreadyFilled: [EntryDraft?] = []
    private var results: [Result<EntryDraft, Error>]

    /// - Parameter results: what successive `extract` calls return, consumed in order. Empty by
    ///   default, in which case every call throws `FakeEntryExtractorError.noScriptedResult`.
    init(results: [Result<EntryDraft, Error>] = []) {
        self.results = results
    }

    func extract(
        transcript: String,
        schema: SchemaDraft,
        alreadyFilled: EntryDraft?,
        writingStyle: WritingStyle
    ) async throws -> EntryDraft {
        receivedTranscripts.append((transcript, schema))
        receivedAlreadyFilled.append(alreadyFilled)
        guard !results.isEmpty else {
            throw FakeEntryExtractorError.noScriptedResult
        }
        return try results.removeFirst().get()
    }
}

enum FakeEntryExtractorError: Error {
    /// `extract` was called with no scripted result left to return.
    case noScriptedResult
}
