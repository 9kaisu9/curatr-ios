import Foundation

/// Identifies one Photo — a Main Photo or one of a Photo Field's. Minted on-device the moment a
/// photo is taken or picked, because it names the Photo's bytes in Storage and the client uploads
/// those itself, after the Entry saves; a retried upload or save lands on the same Photo.
///
/// A List's photo icon is named by one too (#105). It isn't a Photo — it belongs to the List, not
/// an Entry (CONTEXT.md, List) — but its bytes sit in the same bucket and travel the same way, so
/// `PhotoStore`, `PhotoUploads` and `PhotoImage` serve both.
struct PhotoID: Hashable, Sendable {
    let rawValue: UUID

    init(rawValue: UUID = UUID()) {
        self.rawValue = rawValue
    }

    /// The name of this Photo's object in the `photo` Storage bucket. Lowercased because Storage's
    /// policies match it against Postgres's own rendering of `photo.id`, which is lowercase —
    /// `uuidString` would name an object no row claims.
    var objectName: String {
        rawValue.uuidString.lowercased()
    }
}
