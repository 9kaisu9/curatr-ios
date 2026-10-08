import Foundation

/// A List the signed-in Account Watches without owning it. Either still reachable, or a dead tile:
/// access ended — whatever ended it — and only the name it last had is left, for the watcher to
/// dismiss themselves (ADR-0003). The two cases are all there is, so nothing can tell a watcher why.
enum WatchedList: Identifiable, Hashable, Sendable {
    case available(ListSummary)
    case unavailable(listID: ListID, name: String)

    var id: ListID {
        switch self {
        case let .available(summary): summary.id
        case let .unavailable(listID, _): listID
        }
    }
}
