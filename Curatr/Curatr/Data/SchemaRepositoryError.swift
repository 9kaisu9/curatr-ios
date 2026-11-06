import Foundation
import Supabase

/// What the create-List and edit-List flows show when a `SchemaRepository` call fails. Both flows
/// render `error.localizedDescription` verbatim in their alerts, which is what the `LocalizedError`
/// conformance below is for.
///
/// Deliberately coarser than `EntryRepositoryError`: there is no Schema-side counterpart to the
/// Entry cap's "must not disclose the owner's plan/usage" rule (ADR-0005), so the split here is
/// only ever between "that List isn't there" and "the call didn't work".
enum SchemaRepositoryError: Error, Equatable, Sendable {
    /// Asked for a List id there is no List for — or one belonging to another Account, which the
    /// backend deliberately answers identically (see the `schema_rpcs` migration on 'CT002'), so a
    /// probe learns nothing from the difference.
    case listNotFound
    /// A create or save didn't land: a dropped connection, a 5xx, a rejected write.
    case saveFailed
    /// A load didn't come back, or came back in a shape this app can't read.
    case loadFailed
    /// A delete didn't land: a dropped connection, a 5xx.
    case deleteFailed
    /// The signed-in Account is in Quarantine ('CT012'): its Lists are read-only.
    case accountQuarantined
    /// The signed-in Account is in Account Deletion's grace period ('CT016'): its Lists are read-only.
    case accountBeingDeleted
    /// The signed-in Account has been removed ('CT018'): inert, as in Quarantine, for good.
    case accountRemoved
    /// An operator holds this List Private ('CT013'), so it can't be made Public for now.
    case listHeldPrivate
    /// The Account owns as many Lists as it may without Curatr Pro ('CT022', #249). Create List
    /// answers it with the paywall, keeping everything typed.
    case listLimitReached

    /// The owner-only List RPCs' "no such List for you" — `load_schema`'s, `save_schema`'s,
    /// `delete_list`'s and the rest — arrives as a `PostgrestError` carrying the SQLSTATE the
    /// `schema_rpcs` migration reserves for it ('CT002'); a Quarantined Account's write as 'CT012',
    /// one in Account Deletion's grace period as 'CT016', making a held List Public as 'CT013'
    /// (the `report_and_quarantine` and `account_deletion` migrations), and a List over the List
    /// limit as 'CT022' (`curatr_pro_list_limit`). Everything else — a dropped connection, a
    /// 5xx, a decoding failure, the 'CT003'/'CT004' client-bug rejections an owner can neither
    /// cause nor act on, and 'CT009' (regenerating a Private List's Share Link, which the edit flow
    /// never offers) — is whichever generic failure the caller was in the middle of.
    static func classify(_ error: Error, otherwise fallback: SchemaRepositoryError) -> SchemaRepositoryError {
        if let postgrestError = error as? PostgrestError {
            switch postgrestError.code {
            case "CT002": return .listNotFound
            case "CT012": return .accountQuarantined
            case "CT016": return .accountBeingDeleted
            case "CT018": return .accountRemoved
            case "CT013": return .listHeldPrivate
            case "CT022": return .listLimitReached
            default: break
            }
        }
        return fallback
    }
}

extension SchemaRepositoryError: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .listNotFound:
            return "That List no longer exists."
        case .saveFailed:
            return "Couldn't save this List. Check your connection and try again."
        case .loadFailed:
            return "Couldn't load this List. Check your connection and try again."
        case .deleteFailed:
            return "Couldn't delete this List. Check your connection and try again."
        case .accountQuarantined:
            return ModerationNotice.quarantinedWriteMessage
        case .accountBeingDeleted:
            return AccountDeletion.inertWriteMessage
        case .accountRemoved:
            return ModerationNotice.removedWriteMessage
        case .listHeldPrivate:
            return "After a Report, this List can't be made Public for now. Questions? \(ModerationNotice.contactEmail)"
        case .listLimitReached:
            return "You have the most Lists you can without \(CuratrPro.name)."
        }
    }
}
