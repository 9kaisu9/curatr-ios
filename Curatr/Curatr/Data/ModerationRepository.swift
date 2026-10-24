import Foundation

/// The boundary between the app and Reports, and what an operator has done about them (#93). Two
/// conformances: `SupabaseModerationRepository` against Postgres, and `FakeModerationRepository` for
/// tests and the Simulator builds that have no backend.
///
/// Nothing here reads a Report back: once sent, a Report is the operator's alone, never shown to the
/// Account it concerns nor returned to whoever sent it.
protocol ModerationRepository: Sendable {
    /// Sends a Report on a List the signed-in Account can see, one of its Entries, or a Profile.
    /// Throws `.notFound` for one it can no longer see, or a Handle no Account holds.
    func submitReport(_ draft: ReportDraft, about subject: ReportSubject) async throws -> ReportID

    /// Sends an intimate image Report on an Entry the signed-in Account can see. It's never dropped,
    /// and normally hides the Entry from everyone but its owner at once. Throws `.notFound` for an
    /// Entry it can no longer see, and `.invalidEmail` for an address that isn't one.
    func submitIntimateImageReport(
        _ draft: IntimateImageReportDraft,
        about entryID: EntryID,
        in listID: ListID
    ) async throws -> ReportID

    /// Leaves an email address on a Report just sent, so its reporter can be told what was decided.
    /// Once only: throws `.notFound` for a Report that already has one, and `.invalidEmail` for
    /// something that isn't an address.
    func addEmail(_ email: String, to report: ReportID) async throws

    /// Whether the signed-in Account is Quarantined, and which of its Lists are held Private.
    func loadNotices() async throws -> ModerationNotices
}
