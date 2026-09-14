import Foundation

/// Identifies a List once it has been created on the backend.
struct ListID: Hashable, Sendable {
    let rawValue: UUID

    init(rawValue: UUID = UUID()) {
        self.rawValue = rawValue
    }
}
