import Foundation

/// A fake `EntryExtractor` conformance: no network, no model call. Scripted with a queue of
/// results so a test can drive deterministic proposals (including ones with Fields left `nil`)
/// independent of any real extraction call.
actor FakeEntryExtractor: EntryExtractor {
    private(set) var receivedTranscripts: [(transcript: String, schema: SchemaDraft)] = []
    /// What each `extract` call was told was already filled, in call order.
    private(set) var receivedAlreadyFilled: [EntryDraft?] = []
    /// The Writing Style each `extract` call was asked to word things in, in call order.
    private(set) var receivedWritingStyles: [WritingStyle] = []
    private var results: [Result<EntryDraft, Error>]
    private let answer: Answer?

    /// Works a proposal out from what was said and what's already filled, once `results` run out.
    typealias Answer = @Sendable (_ transcript: String, _ schema: SchemaDraft, _ alreadyFilled: EntryDraft?) -> EntryDraft

    /// - Parameter results: what successive `extract` calls return, consumed in order. Empty by
    ///   default, in which case every call throws `FakeEntryExtractorError.noScriptedResult`.
    init(results: [Result<EntryDraft, Error>] = [], answer: Answer? = nil) {
        self.results = results
        self.answer = answer
    }

    func extract(
        transcript: String,
        schema: SchemaDraft,
        alreadyFilled: EntryDraft?,
        writingStyle: WritingStyle
    ) async throws -> EntryDraft {
        receivedTranscripts.append((transcript, schema))
        receivedAlreadyFilled.append(alreadyFilled)
        receivedWritingStyles.append(writingStyle)
        guard !results.isEmpty else {
            if let answer { return answer(transcript, schema, alreadyFilled) }
            throw FakeEntryExtractorError.noScriptedResult
        }
        return try results.removeFirst().get()
    }

    /// For the Simulator: the first thing said names a Favorite Entry, and the next fills every
    /// required Text Field, so a List with one asks for it.
    static let fillingRequiredOnFollowUp: Answer = { transcript, schema, alreadyFilled in
        var entry = EntryDraft(schema: schema)
        guard let alreadyFilled, !alreadyFilled.trimmedName.isEmpty else {
            entry.setProposedName(transcript)
            if schema.ratingEnabled { entry.setProposedRating(8.5) }
            if schema.placesEnabled {
                entry.setProposedPlace(Place(latitude: 51.5051, longitude: -0.0912, name: "Monmouth Coffee", address: "2 Park St, London"))
            }
            entry.setProposedFavorite(true)
            return entry
        }
        for field in schema.fields where field.isRequired && field.type == .text {
            entry.setProposedFieldValue(.text(transcript), for: field.id)
        }
        return entry
    }
}

enum FakeEntryExtractorError: Error {
    /// `extract` was called with no scripted result left to return.
    case noScriptedResult
}
