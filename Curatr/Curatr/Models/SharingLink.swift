import Foundation

/// A link that reaches a List its holder doesn't own: a grant-link an owner generated for one
/// invitee, or a Public List's Share Link. Either opens the List before anything is claimed or
/// Watched (ADR-0004).
///
/// The one place a link's URL is spelled. It is a `curatr://` custom scheme for now, because it
/// opens the app on a free Apple team with no web domain. When the Share Link page (#89) gives
/// Curatr a domain and Universal Links become possible, `url` moves to `https` there and
/// `init(url:)` learns that form too. `onOpenURL` delivers both the same way, so nothing else
/// changes.
enum SharingLink: Hashable, Sendable {
    case grant(token: String)
    case shareLink(token: String)

    static let scheme = "curatr"

    var token: String {
        switch self {
        case let .grant(token), let .shareLink(token): token
        }
    }

    var isGrant: Bool {
        if case .grant = self { true } else { false }
    }

    var url: URL {
        var components = URLComponents()
        components.scheme = Self.scheme
        switch self {
        case let .grant(token):
            components.host = "grant"
            components.path = "/" + token
        case let .shareLink(token):
            components.host = "share"
            components.path = "/" + token
        }
        return components.url!
    }

    /// nil for any URL that isn't exactly `curatr://grant/<token>` or `curatr://share/<token>`.
    init?(url: URL) {
        guard url.scheme == Self.scheme else { return nil }
        let segments = url.path.split(separator: "/", omittingEmptySubsequences: false).dropFirst()
        guard segments.count == 1, let token = segments.first.map(String.init), !token.isEmpty else {
            return nil
        }
        switch url.host {
        case "grant": self = .grant(token: token)
        case "share": self = .shareLink(token: token)
        default: return nil
        }
    }
}
