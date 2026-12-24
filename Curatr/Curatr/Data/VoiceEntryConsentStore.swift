import Foundation

/// The boundary between the Add Entry screen and where a Voice Entry consent decision is
/// persisted. The real conformance (`SupabaseVoiceEntryConsentStore`) writes to the Account
/// server-side, per #66, so a decision follows the Account across every device, never once per
/// install.
protocol VoiceEntryConsentStore: Sendable {
    /// `nil` when `accountID` has never decided.
    func status(for accountID: AccountID) async throws -> VoiceEntryConsentStatus?

    /// Whether `accountID` accepted the consent as worded now, covering Describe a List as well as
    /// Voice Entry (#245). An acceptance of the older, Voice Entry-only wording still allows Voice
    /// Entry, but not this: that Account is asked again the first time it describes a List.
    func coversListProposals(for accountID: AccountID) async throws -> Bool

    /// Records `accountID`'s decision on the consent as worded now, replacing any earlier one: "Not
    /// now" can later become a yes, and a yes can be withdrawn from the Account's own Profile (#197).
    /// Throws `VoiceEntryConsentError.notSaved` when it couldn't be saved.
    func recordDecision(_ status: VoiceEntryConsentStatus, for accountID: AccountID) async throws
}

enum VoiceEntryConsentError: Error, Equatable, LocalizedError {
    case notSaved

    /// Shown under a title that says what didn't save.
    var errorDescription: String? {
        "Check your connection and try again."
    }
}
