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
