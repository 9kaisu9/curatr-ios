import Foundation
import Supabase

/// What the Profile screens show when a `ProfileRepository` call fails.
enum ProfileRepositoryError: Error, Equatable, Sendable {
    /// No Account holds that Handle ('CT010', the dead Share Link's answer).
    case profileNotFound
    case saveFailed
    case loadFailed

    static func classify(_ error: Error, otherwise fallback: ProfileRepositoryError) -> ProfileRepositoryError {
        if let postgrestError = error as? PostgrestError, postgrestError.code == "CT010" {
            return .profileNotFound
        }
        return fallback
    }
}

extension ProfileRepositoryError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .profileNotFound:
            "There's no Profile at this address."
        case .saveFailed:
            "Couldn't save your Profile. Check your connection and try again."
        case .loadFailed:
            "Couldn't load this Profile. Check your connection and try again."
        }
    }
}
