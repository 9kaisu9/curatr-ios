import Foundation

/// The boundary between the Voice Entry flow and the server's count of what's left (#92). The real
/// conformance is `SupabaseVoiceEntryAllowanceStore`; `FakeEntitlement` stands in elsewhere.
protocol VoiceEntryAllowanceStore: Sendable {
    func allowance() async throws -> VoiceEntryAllowance
}
