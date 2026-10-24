import Foundation

/// The boundary between the Add Entry screen and where a Voice Entry consent decision is
/// persisted. The real conformance (`SupabaseVoiceEntryConsentStore`) writes to the Account
/// server-side, per #66, so a decision follows the Account across every device, never once per
/// install.
protocol VoiceEntryConsentStore: Sendable {
    /// `nil` when `accountID` has never decided.
    func status(for accountID: AccountID) async throws -> VoiceEntryConsentStatus?

    /// Records `accountID`'s decision, replacing any earlier one: "Not now" can later become a yes,
    /// and a yes can be withdrawn from the Account's own Profile (#197).
    func recordDecision(_ status: VoiceEntryConsentStatus, for accountID: AccountID) async throws
}
