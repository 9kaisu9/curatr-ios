import Foundation

/// How a `PhotoStore` upload can fail in a way worth telling apart from the rest (#104).
enum PhotoStoreError: Error, Equatable, Sendable {
    /// The backend will never store these bytes, however often they're sent: no live Photo in a
    /// List this Account can edit claims them. Its Entry never saved, or the Photo, its Entry or
    /// its List has gone since, or the Account can no longer write (Quarantine, Account Deletion).
    /// Every other failure is worth a retry.
    case refused
}
