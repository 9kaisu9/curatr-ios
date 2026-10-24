import Foundation

/// A link that reaches a List its holder doesn't own: a grant-link an owner generated for one
/// invitee, or a Public List's Share Link. Either opens the List before anything is claimed or
/// Watched (ADR-0004).
///
/// The one place a link's URL is spelled. `url` is still the `curatr://` custom scheme, because it
/// opens the app on a free Apple team with no web domain. `init(url:)` also reads the Share Link
/// page's https forms (#108), which reach the app as Universal Links once it carries the Associated
/// Domains entitlement (Release only, so paid enrolment) and the domain is live (#35). `url` moves
/// to https then — Share Links only, since the page has no grant-link route — and the custom
/// scheme stays so links already sent keep opening. `onOpenURL` delivers both forms the same way.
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

    /// The Share Link page's domains (`worker/`): the page's own, and the subdomain its Watch link
    /// is served from so iOS hands that tap to the app. The Smart App Banner names a List on either
    /// (`/share/<token>`, never Watch). Both are claimed in `Curatr.entitlements`,
    /// and are the domains `worker/wrangler.toml` serves (`APP_LINK_ORIGIN`).
    static let webHosts: Set<String> = ["getcuratr.app", "app.getcuratr.app"]

    /// nil for any URL that isn't exactly `curatr://grant/<token>` or `curatr://share/<token>`, or
    /// one of the Share Link page's: `/share/<token>`, `/share/<token>/<entry id>` (the List's, for
    /// now) or `/watch/<token>`.
    init?(url: URL) {
        guard let opening = Self.opening(url) else { return nil }
        self = opening.link
    }

    /// The link a URL reaches, and whether it asks to Watch straight away: the page's "Watch in the
    /// Curatr app" (`/watch/<token>`), which Watches on open as "Sign In to Watch" does.
    static func opening(_ url: URL) -> (link: SharingLink, watchOnOpen: Bool)? {
        if url.scheme == scheme {
            let segments = url.path.split(separator: "/", omittingEmptySubsequences: false).dropFirst()
            guard segments.count == 1, let token = segments.first.map(String.init), !token.isEmpty else {
                return nil
            }
            switch url.host {
            case "grant": return (.grant(token: token), false)
            case "share": return (.shareLink(token: token), false)
            default: return nil
            }
        }

        guard url.scheme == "https", let host = url.host, webHosts.contains(host) else { return nil }
        let segments = url.path.split(separator: "/", omittingEmptySubsequences: false).dropFirst().map(String.init)
        guard segments.count >= 2, !segments[1].isEmpty, !segments.contains("") else { return nil }
        let token = segments[1]
        switch (segments[0], segments.count) {
        case ("share", 2), ("share", 3): return (.shareLink(token: token), false)
        case ("watch", 2): return (.shareLink(token: token), true)
        default: return nil
        }
    }
}
