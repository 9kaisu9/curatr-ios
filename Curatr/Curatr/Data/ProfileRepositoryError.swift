import Foundation
import Supabase

/// What the Profile screens show when a `ProfileRepository` call fails.
enum ProfileRepositoryError: Error, Equatable, Sendable {
    /// No Account holds that Handle, or its Profile isn't public ('CT010', the dead Share Link's
    /// answer).
    case profileNotFound
    /// The signed-in Account is in Quarantine ('CT012'), which keeps its Profile from being edited.
    case accountQuarantined
    /// The signed-in Account is in Account Deletion's grace period ('CT016'), so its Profile can't be edited.
    case accountBeingDeleted
    /// The signed-in Account has been removed ('CT018'): inert, as in Quarantine, for good.
    case accountRemoved
    /// An operator holds this Profile ('CT015'), so it can't be edited for now.
    case profileHeld
    /// Not a Handle anyone may have ('CT019'): its shape, or a reserved word.
    case handleNotAllowed
    /// Another Account has that Handle, or holds it for 30 days after letting it go ('CT020').
    case handleTaken
    /// The public Profile changed its Handle within the last 30 days ('CT021').
    case renamedTooRecently
    case saveFailed
    case loadFailed

    static func classify(_ error: Error, otherwise fallback: ProfileRepositoryError) -> ProfileRepositoryError {
        if let postgrestError = error as? PostgrestError {
            switch postgrestError.code {
            case "CT010": return .profileNotFound
            case "CT012": return .accountQuarantined
            case "CT016": return .accountBeingDeleted
            case "CT018": return .accountRemoved
            case "CT015": return .profileHeld
            case "CT019": return .handleNotAllowed
            case "CT020": return .handleTaken
            case "CT021": return .renamedTooRecently
            default: break
            }
        }
        return fallback
    }
}

extension ProfileRepositoryError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .profileNotFound:
            "There's no Profile at this address."
        case .accountQuarantined:
            ModerationNotice.quarantinedWriteMessage
        case .accountBeingDeleted:
            AccountDeletion.inertWriteMessage
        case .accountRemoved:
            ModerationNotice.removedWriteMessage
        case .profileHeld:
            ModerationNotice.profileHeldWriteMessage
        case .handleNotAllowed:
            "That Handle can't be used. Try another."
        case .handleTaken:
            "That Handle is taken. Try another."
        case .renamedTooRecently:
            "While your Profile is public, your Handle can change once every 30 days."
        case .saveFailed:
            "Couldn't save your Profile. Check your connection and try again."
        case .loadFailed:
            "Couldn't load this Profile. Check your connection and try again."
        }
    }
}
