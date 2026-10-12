import Foundation
import Supabase

/// What the Report screens show when a `ModerationRepository` call fails.
enum ModerationRepositoryError: Error, Equatable, Sendable {
    /// What was being reported isn't there for this Account any more ('CT002' for the List, 'CT005'
    /// for the Entry, 'CT010' for a Profile), or — leaving an email — the Report already has one
    /// ('CT010').
    case notFound
    /// 'CT014', a Report input the backend won't accept. In practice only an email address meets
    /// it: the form checks a Report's category and account of the problem before sending.
    case invalidEmail
    case saveFailed
    case loadFailed

    static func classify(_ error: Error, otherwise fallback: ModerationRepositoryError) -> ModerationRepositoryError {
        if let postgrestError = error as? PostgrestError {
            switch postgrestError.code {
            case "CT002", "CT005", "CT010": return .notFound
            case "CT014": return .invalidEmail
            default: break
            }
        }
        return fallback
    }
}

extension ModerationRepositoryError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .notFound:
            "This isn't there to report any more."
        case .invalidEmail:
            "That doesn't look like an email address."
        case .saveFailed:
            "Couldn't send that. Check your connection and try again."
        case .loadFailed:
            "Couldn't load this. Check your connection and try again."
        }
    }
}
