import Foundation

/// What a Voice Entry from Siri needs of the signed-in Account's backends.
struct SiriBackend: Sendable {
    let accountID: AccountID
    let schemaRepository: SchemaRepository
    let sharingRepository: SharingRepository
    let entryRepository: EntryRepository
    let extractor: EntryExtractor
    let consentStore: VoiceEntryConsentStore
    let allowanceStore: VoiceEntryAllowanceStore
    /// Keeps what was said server-side, as every Voice Entry's transcript is (CONTEXT.md).
    var keepTranscript: @Sendable (String) async -> Void = { _ in }

    func editableLists() async throws -> EditableLists {
        async let owned = schemaRepository.loadOwnedLists()
        async let watched = sharingRepository.loadWatchedLists()
        return try await EditableLists(owned: owned, watched: watched)
    }

    /// A blank Entry on `list`, with the List read afresh: one shared for editing arrives in
    /// `editableLists` without its Writing Style.
    func startEntry(on list: ListSummary) async throws -> SiriVoiceEntry {
        async let schema = schemaRepository.load(listID: list.id)
        async let details = schemaRepository.loadListDetails(listID: list.id)
        var list = list
        list.details = try await details
        return SiriVoiceEntry(
            list: list,
            schema: try await schema,
            extractor: extractor,
            entryRepository: entryRepository,
            allowanceStore: allowanceStore,
            keepTranscript: keepTranscript
        )
    }
}

/// Whether Siri can start a Voice Entry now (#234): the Lists to offer, or the one thing in the way.
enum SiriVoiceEntryStart: Equatable, Sendable {
    case ready(EditableLists)
    case blocked(SiriVoiceEntryBlock)

    /// `backend` is nil while nobody is signed in. Asked before anything is said, as the app asks
    /// before recording (#7).
    static func check(isOnline: Bool, backend: SiriBackend?) async -> SiriVoiceEntryStart {
        // First: signed out can't be told from a session that couldn't be renewed offline.
        guard isOnline else { return .blocked(.unreachable) }
        guard let backend else { return .blocked(.notSignedIn) }
        do {
            guard try await backend.consentStore.status(for: backend.accountID) == .accepted else {
                return .blocked(.noConsent)
            }
            // One that can't be read doesn't block, as in the app: the server refuses one too many.
            switch (try? await backend.allowanceStore.allowance())?.gate ?? .record {
            case .record: break
            case .paywall: return .blocked(.trialGrantSpent)
            case let .waitForReset(resetsAt): return .blocked(.monthSpent(resetsAt))
            }
            let lists = try await backend.editableLists()
            return lists.all.isEmpty ? .blocked(.noEditableLists) : .ready(lists)
        } catch {
            return .blocked(.unreachable)
        }
    }
}

/// Why Siri can't start a Voice Entry, said in one sentence, and the screen that puts it right.
enum SiriVoiceEntryBlock: Equatable, Sendable {
    /// Offline, or Curatr's server didn't answer.
    case unreachable
    case notSignedIn
    case noConsent
    case trialGrantSpent
    /// A subscriber's month is spent: nothing more to buy, only the reset to wait for.
    case monthSpent(Date?)
    case noEditableLists

    var opening: SiriOpening? {
        switch self {
        case .notSignedIn: .signIn
        case .noConsent: .voiceEntryConsent
        case .trialGrantSpent: .curatrPro
        case .unreachable, .monthSpent, .noEditableLists: nil
        }
    }

    /// `locale` only words the reset's date.
    func reason(locale: Locale = .current) -> LocalizedStringResource {
        switch self {
        case .unreachable:
            return SiriText.text("Curatr can't be reached right now, so check your connection and try again.")
        case .notSignedIn:
            return SiriText.text("You need to sign in to Curatr first.")
        case .noConsent:
            return SiriText.text("You need to allow Voice Entry in Curatr first.")
        case .trialGrantSpent:
            return SiriText.text("You've used all your free Voice Entries, and \(CuratrPro.name) includes more each month.")
        case .monthSpent(nil):
            return SiriText.text("You've used all of this month's Voice Entries.")
        case let .monthSpent(resetsAt?):
            let day = VoiceEntryAllowance.resetDay(resetsAt, locale: locale)
            return SiriText.text("You've used all of this month's Voice Entries, and more arrive on \(day).")
        case .noEditableLists:
            return SiriText.text("You don't have a List you can add to yet.")
        }
    }
}

/// A screen Siri opens Curatr on.
enum SiriOpening: Equatable, Sendable {
    case signIn
    case voiceEntryConsent
    case curatrPro
    /// Voice Entry for this List, waiting on its record button.
    case speakEntry(ListSummary)
    /// Add Entry for this List, filled in with what Siri heard.
    case addEntry(ListSummary, EntryDraft)
}
