import Foundation

/// A List's Visibility, per CONTEXT.md's Sharing entry: Private (no anonymous surface at all) or
/// Public (a permanent Share Link plus a listing on the owner's Profile — the two always come
/// together, never one without the other).
enum Visibility: Equatable, Sendable {
    case `private`
    case `public`
}
