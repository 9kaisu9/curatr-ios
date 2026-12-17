import Foundation

/// A fake `VoiceEntryConsentStore` conformance: no network, no backend. Records what it was passed
/// so tests can assert on it, and lets the Add Entry UI run end-to-end before a real backend call
/// exists.
actor FakeVoiceEntryConsentStore: VoiceEntryConsentStore {
    private var statusesByAccountID: [AccountID: VoiceEntryConsentStatus]
    /// Accounts whose decision was on the older, Voice Entry-only wording (#245).
    private var acceptedEarlierWording: Set<AccountID>
    private(set) var recordedDecisions: [(accountID: AccountID, status: VoiceEntryConsentStatus)] = []
    /// When set, `status` throws this instead of returning.
    private let statusError: Error?
    /// When set, `recordDecision` throws this instead of recording.
    private let recordError: Error?

    init(
        statusesByAccountID: [AccountID: VoiceEntryConsentStatus] = [:],
        acceptedEarlierWording: Set<AccountID> = [],
        statusError: Error? = nil,
        recordError: Error? = nil
    ) {
        self.statusesByAccountID = statusesByAccountID
        self.acceptedEarlierWording = acceptedEarlierWording
        self.statusError = statusError
        self.recordError = recordError
    }

    func status(for accountID: AccountID) async throws -> VoiceEntryConsentStatus? {
        if let statusError {
            throw statusError
        }
        return statusesByAccountID[accountID]
    }

    func coversListProposals(for accountID: AccountID) async throws -> Bool {
        if let statusError {
            throw statusError
        }
        return statusesByAccountID[accountID] == .accepted && !acceptedEarlierWording.contains(accountID)
    }

    func recordDecision(_ status: VoiceEntryConsentStatus, for accountID: AccountID) async throws {
        if let recordError {
            throw recordError
        }
        recordedDecisions.append((accountID, status))
        acceptedEarlierWording.remove(accountID)
        statusesByAccountID[accountID] = status
    }
}
