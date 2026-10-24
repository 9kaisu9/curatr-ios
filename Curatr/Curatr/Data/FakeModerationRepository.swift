import Foundation

/// A fake `ModerationRepository` conformance: no network, no backend. Records what's reported, and
/// answers whichever notices it was given, so the Report sheet and the moderation banners run on
/// the Simulator.
actor FakeModerationRepository: ModerationRepository {
    struct Submitted: Equatable, Sendable {
        let subject: ReportSubject
        let category: ReportCategory
        let details: String
    }

    private(set) var submitted: [Submitted] = []
    private var emails: [ReportID: String] = [:]
    private var reportIDs: Set<ReportID> = []
    private let notices: ModerationNotices

    init(notices: ModerationNotices = .none) {
        self.notices = notices
    }

    func submitReport(_ draft: ReportDraft, about subject: ReportSubject) async throws -> ReportID {
        guard draft.issues.isEmpty, let category = draft.category else { throw ModerationRepositoryError.saveFailed }
        submitted.append(Submitted(subject: subject, category: category, details: draft.trimmedDetails))
        let reportID = ReportID(rawValue: UUID())
        reportIDs.insert(reportID)
        return reportID
    }

    func submitIntimateImageReport(
        _ draft: IntimateImageReportDraft,
        about entryID: EntryID,
        in listID: ListID
    ) async throws -> ReportID {
        guard draft.issues.isEmpty else { throw ModerationRepositoryError.saveFailed }
        guard draft.trimmedEmail.contains("@") else { throw ModerationRepositoryError.invalidEmail }
        submitted.append(Submitted(subject: .entry(entryID, in: listID), category: .intimateImage, details: draft.trimmedDetails))
        let reportID = ReportID(rawValue: UUID())
        reportIDs.insert(reportID)
        emails[reportID] = draft.trimmedEmail
        return reportID
    }

    func addEmail(_ email: String, to report: ReportID) async throws {
        guard email.contains("@") else { throw ModerationRepositoryError.invalidEmail }
        guard reportIDs.contains(report), emails[report] == nil else { throw ModerationRepositoryError.notFound }
        emails[report] = email
    }

    func loadNotices() async throws -> ModerationNotices {
        notices
    }
}
