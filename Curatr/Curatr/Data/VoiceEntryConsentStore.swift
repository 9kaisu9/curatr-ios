import Foundation

/// The boundary between the Add Entry screen and where a Voice Entry consent decision is
/// persisted. The real conformance (`SupabaseVoiceEntryConsentStore`) writes to the Account
/// server-side, per #66, so a decision follows the Account across every device and is asked at
/// most once per Account, never once per install.
protocol VoiceEntryConsentStore: Sendable {
    /// `nil` when `accountID` has never decided.
    func status(for accountID: AccountID) async throws -> VoiceEntryConsentStatus?

    /// Records `accountID`'s first-ever decision. A decision is final — there's no path to change
    /// it once made.
    func recordDecision(_ status: VoiceEntryConsentStatus, for accountID: AccountID) async throws
}
