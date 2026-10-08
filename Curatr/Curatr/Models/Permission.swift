import Foundation

/// What a party other than the owner may do with a List (CONTEXT.md, Permission): view reads its
/// Entries and Watches it; edit also adds and changes Entries. Never the Schema, Visibility or
/// Sharing — those are the owner's alone, whatever Permission anyone else holds.
enum Permission: String, Hashable, Sendable {
    case view
    case edit
}
