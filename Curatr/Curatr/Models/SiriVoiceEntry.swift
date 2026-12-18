import Foundation

/// A Voice Entry started from Siri (#234), from the first thing said to the Entry being saved: the
/// Entry as filled so far, and what Siri does next. Knows nothing of Siri itself — `AddEntryIntent`
/// does the asking and showing — and writes nothing until `save()`, which is only called once the
/// user has chosen Save.
struct SiriVoiceEntry: Sendable {
    enum Choice: Equatable, Sendable {
        case save
        /// Answer again, for what's still missing.
        case sayMore
        case finishInCuratr
        case cancel
    }

    let list: ListSummary
    let schema: SchemaDraft
    private(set) var entry: EntryDraft
    /// What went wrong with the last thing asked for, to say alongside the next question.
    private(set) var notice: LocalizedStringResource?

    private var hasResult = false
    private var isOutOfVoiceEntries = false
    private let extractor: EntryExtractor
    private let entryRepository: EntryRepository
    private let allowanceStore: VoiceEntryAllowanceStore
    private let keepTranscript: @Sendable (String) async -> Void

    init(
        list: ListSummary,
        schema: SchemaDraft,
        extractor: EntryExtractor,
        entryRepository: EntryRepository,
        allowanceStore: VoiceEntryAllowanceStore,
        keepTranscript: @escaping @Sendable (String) async -> Void = { _ in }
    ) {
        self.list = list
        self.schema = schema
        self.extractor = extractor
        self.entryRepository = entryRepository
        self.allowanceStore = allowanceStore
        self.keepTranscript = keepTranscript
        entry = EntryDraft(schema: schema)
    }

    /// Sends what was said through extraction, as one recording in the app is — charged the same,
    /// worded in the List's Writing Style — and adds what comes back to what's already filled. Throws
    /// only for the first thing said: once something is filled, a failure keeps it and leaves a `notice`.
    mutating func hear(_ transcript: String) async throws {
        notice = nil
        await keepTranscript(transcript)
        let proposal: EntryDraft
        do {
            proposal = try await extractor.extract(
                transcript: transcript, schema: schema, alreadyFilled: entry, writingStyle: list.details.writingStyle
            )
        } catch {
            guard hasResult else { throw error }
            isOutOfVoiceEntries = (error as? EntryExtractorError) == .quotaExhausted
            notice = SiriText.text(for: error)
            return
        }
        entry = entry.merging(voiceProposal: proposal)
        // `merging` leaves the mark out, as Add Entry has nowhere to show it. Siri's card does.
        if proposal.isFavorite { entry.setProposedFavorite(true) }
        hasResult = true
        // Known before asking for more, not after taking an answer that would only be refused.
        if !missing.isEmpty, let allowance = try? await allowanceStore.allowance(), allowance.gate != .record {
            isOutOfVoiceEntries = true
            notice = SiriText.text(for: EntryExtractorError.quotaExhausted)
        }
    }

    /// Writes the Entry, through the same save as Add Entry's. `false` when it didn't, with the
    /// reason in `notice`; saving again is safe, as the Entry keeps its id.
    mutating func save() async -> Bool {
        notice = nil
        guard missing.isEmpty else { return false }
        do {
            _ = try await entryRepository.save(entry: entry, to: list.id)
            return true
        } catch {
            notice = SiriText.text(for: error)
            return false
        }
    }

    /// The names of the required values the Entry still lacks.
    var missing: [String] {
        entry.validate(against: schema).map { $0.name(in: schema) }
    }

    /// Those of `missing` that speech can fill: anything but a Photo.
    var missingSayable: [String] {
        entry.validate(against: schema).filter { issue in
            guard case let .missingRequiredField(id) = issue else { return true }
            return schema.field(id)?.type != .photo
        }.map { $0.name(in: schema) }
    }

    /// What the user can do with the Entry as it stands. Save is there only once nothing is missing.
    var choices: [Choice] {
        if missing.isEmpty { return [.save, .finishInCuratr, .cancel] }
        if missingSayable.isEmpty || isOutOfVoiceEntries { return [.finishInCuratr, .cancel] }
        return [.sayMore, .finishInCuratr, .cancel]
    }
}
