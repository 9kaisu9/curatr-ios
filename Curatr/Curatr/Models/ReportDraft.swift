import Foundation

/// A Report being written: a category and the reporter's account of the problem, both required
/// before it can be sent.
struct ReportDraft: Equatable, Sendable {
    /// As `submit_report` allows.
    static let maxDetailsLength = 5000

    enum Issue: Equatable, Sendable {
        case noCategory
        case noDetails
        case detailsTooLong
    }

    var category: ReportCategory?
    var details = ""

    var trimmedDetails: String {
        details.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// What stops it being sent, in the order the form shows them; empty when it's ready.
    var issues: [Issue] {
        var issues: [Issue] = []
        if category == nil { issues.append(.noCategory) }
        if trimmedDetails.isEmpty {
            issues.append(.noDetails)
        } else if trimmedDetails.count > Self.maxDetailsLength {
            issues.append(.detailsTooLong)
        }
        return issues
    }
}

/// An intimate image Report being written (CONTEXT.md, Report; UK Online Safety Act s.20A): always
/// about one Entry. Who the reporter is to the person shown, an address to reach them at, and their
/// confirmation of the declarations are required; an account of the problem isn't.
struct IntimateImageReportDraft: Equatable, Sendable {
    enum SubjectRole: String, CaseIterable, Sendable {
        case subject
        case actingForSubject = "acting_for_subject"

        var label: String {
            switch self {
            case .subject: "Me"
            case .actingForSubject: "Someone I'm acting for"
            }
        }
    }

    enum Issue: Equatable, Sendable {
        case noSubjectRole
        case noEmail
        case detailsTooLong
        case notDeclared
    }

    /// What the reporter confirms by turning `declared` on: each s.20A declaration, in one sentence.
    static let declaration =
        "I confirm this is an intimate image, that I'm the person shown or acting for them, and that this report is made in good faith and is true to the best of my knowledge."

    var subjectRole: SubjectRole?
    var email = ""
    var details = ""
    var declared = false

    var trimmedEmail: String {
        email.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var trimmedDetails: String {
        details.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// What stops it being sent, in the order the form shows them; empty when it's ready. Whether the
    /// address is one is the backend's to say.
    var issues: [Issue] {
        var issues: [Issue] = []
        if subjectRole == nil { issues.append(.noSubjectRole) }
        if trimmedEmail.isEmpty { issues.append(.noEmail) }
        if trimmedDetails.count > ReportDraft.maxDetailsLength { issues.append(.detailsTooLong) }
        if !declared { issues.append(.notDeclared) }
        return issues
    }
}
