import Foundation
import Supabase

/// What the Sharing screens show when a `SharingRepository` call fails.
enum SharingRepositoryError: Error, Equatable, Sendable {
    /// The link doesn't open anything: no such token, expired, already claimed by someone else, or
    /// a Share Link since regenerated. The backend answers all of them the same way ('CT010'), and
    /// so does this.
    case linkNotFound
    /// Not one of the caller's Lists ('CT002'): Sharing's owner-only calls answer someone else's
    /// List exactly as a missing one.
    case listNotFound
    /// The signed-in Account is in Quarantine ('CT012'), so it can't share anything.
    case accountQuarantined
    /// The signed-in Account is in Account Deletion's grace period ('CT016'), so it can't share anything.
    case accountBeingDeleted
    /// The signed-in Account has been removed ('CT018'): inert, as in Quarantine, for good.
    case accountRemoved
    case saveFailed
    case loadFailed

    static func classify(_ error: Error, otherwise fallback: SharingRepositoryError) -> SharingRepositoryError {
        if let postgrestError = error as? PostgrestError {
            switch postgrestError.code {
            case "CT010": return .linkNotFound
            case "CT002": return .listNotFound
            case "CT012": return .accountQuarantined
            case "CT016": return .accountBeingDeleted
            case "CT018": return .accountRemoved
            default: break
            }
        }
        return fallback
    }
}

extension SharingRepositoryError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .linkNotFound:
            return "This link has expired or has already been used."
        case .listNotFound:
            return "That List no longer exists."
        case .accountQuarantined:
            return ModerationNotice.quarantinedWriteMessage
        case .accountBeingDeleted:
            return AccountDeletion.inertWriteMessage
        case .accountRemoved:
            return ModerationNotice.removedWriteMessage
        case .saveFailed:
            return "Couldn't save that. Check your connection and try again."
        case .loadFailed:
            return "Couldn't load this. Check your connection and try again."
        }
    }
}
