import Foundation

/// Identifies an Entry once it has been created on the backend.
struct EntryID: Hashable, Sendable {
    let rawValue: UUID

    init(rawValue: UUID = UUID()) {
        self.rawValue = rawValue
    }
}
