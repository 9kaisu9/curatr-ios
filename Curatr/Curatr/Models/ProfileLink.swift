import Foundation

/// A link to an Account's Profile, as the Profile screen hands it out. Like `SharingLink`, it's a
/// `curatr://` custom scheme for now — `curatr://profile/<handle>` — because it opens the app on a
/// free Apple team with no web domain; the web Profile at `/@handle` takes over once Universal
/// Links are possible (#10).
struct ProfileLink: Hashable, Sendable, Identifiable {
    let handle: String

    var id: String { handle }

    init(handle: String) {
        self.handle = handle
    }

    var url: URL {
        var components = URLComponents()
        components.scheme = SharingLink.scheme
        components.host = "profile"
        components.path = "/" + handle
        return components.url!
    }

    /// nil for any URL that isn't exactly `curatr://profile/<handle>`, a Handle being
    /// `[a-z0-9_]{3,20}` — in any case, since Handles are found whatever case they're typed in.
    init?(url: URL) {
        guard url.scheme == SharingLink.scheme, url.host == "profile" else { return nil }
        let segments = url.path.split(separator: "/", omittingEmptySubsequences: false).dropFirst()
        guard segments.count == 1, let handle = segments.first.map({ $0.lowercased() }),
              handle.wholeMatch(of: /[a-z0-9_]{3,20}/) != nil
        else { return nil }
        self.handle = handle
    }
}
