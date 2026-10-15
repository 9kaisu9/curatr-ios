import Foundation

/// A fake `SharingRepository` conformance: no network, no backend, one Account's view of things.
/// Records what it was asked to do, so tests can assert on it, and lets the Sharing screens run on
/// the Simulator.
///
/// Links it generates open through `previewSource`, so on the Simulator an owner can generate a
/// grant-link and follow it (`xcrun simctl openurl booted <link>`) to see the invitee's side.
actor FakeSharingRepository: SharingRepository {
    private(set) var revokedGrants: [(listID: ListID, accountID: AccountID)] = []
    private var previewsByLink: [SharingLink: SharedListPreview]
    private var membershipByListID: [ListID: Membership]
    private var shareLinksByListID: [ListID: SharingLink]
    private var watchedLists: [WatchedList]
    private let previewSource: @Sendable (ListID) async -> SharedListPreview?
    private let linkPhotoStore: PhotoStore

    /// - Parameters:
    ///   - previewsByLink: what `open` shows for a link it didn't generate itself.
    ///   - previewSource: what a link `createGrantLink` generates opens to, before its Permission is
    ///     applied. nil (the default) leaves those links opening nothing.
    ///   - photoStore: where every link's preview fetches its Photos from. On the Simulator, the
    ///     store the owner's own Photos went to, so a link to their List shows them.
    init(
        previewsByLink: [SharingLink: SharedListPreview] = [:],
        membershipByListID: [ListID: Membership] = [:],
        shareLinksByListID: [ListID: SharingLink] = [:],
        watchedLists: [WatchedList] = [],
        previewSource: @escaping @Sendable (ListID) async -> SharedListPreview? = { _ in nil },
        photoStore: PhotoStore = FakePhotoStore()
    ) {
        self.previewsByLink = previewsByLink
        self.membershipByListID = membershipByListID
        self.shareLinksByListID = shareLinksByListID
        self.watchedLists = watchedLists
        self.previewSource = previewSource
        linkPhotoStore = photoStore
    }

    func createGrantLink(for listID: ListID, permission: Permission) async throws -> SharingLink {
        let link = SharingLink.grant(token: UUID().uuidString)
        if let preview = await previewSource(listID) {
            previewsByLink[link] = SharedListPreview(
                listID: preview.listID,
                permission: permission,
                details: preview.details,
                schema: preview.schema,
                entries: preview.entries
            )
        }
        return link
    }

    func loadShareLink(for listID: ListID) async throws -> SharingLink? {
        shareLinksByListID[listID]
    }

    func loadMembership(for listID: ListID) async throws -> Membership {
        membershipByListID[listID] ?? Membership()
    }

    func revokeGrant(on listID: ListID, from accountID: AccountID) async throws {
        revokedGrants.append((listID, accountID))
        membershipByListID[listID]?.grants.removeAll { $0.accountID == accountID }
    }

    func open(_ link: SharingLink) async throws -> SharedListPreview {
        // As the backend does for the Account that claimed it, a claimed grant-link still opens: this
        // fake is only ever that one Account.
        guard let preview = previewsByLink[link] else {
            throw SharingRepositoryError.linkNotFound
        }
        return preview
    }

    nonisolated func photoStore(for link: SharingLink) -> PhotoStore {
        linkPhotoStore
    }

    /// Watching again — a retry, or after dismissing — puts the List back rather than adding it twice.
    func watch(_ link: SharingLink) async throws -> ListID {
        let preview = try await open(link)
        if !watchedLists.contains(where: { $0.id == preview.listID }) {
            let summary = ListSummary(
                id: preview.listID, details: preview.details, access: .watching(preview.permission, invited: link.isGrant)
            )
            watchedLists.insert(.available(summary), at: 0)
        }
        return preview.listID
    }

    func loadWatchedLists() async throws -> [WatchedList] {
        watchedLists
    }

    /// Leaving a List reached through a grant uses up the invite that reached it, as the backend's
    /// claimed link stops opening once its grant is gone.
    func leave(_ listID: ListID) async throws {
        watchedLists.removeAll { $0.id == listID }
        previewsByLink = previewsByLink.filter { link, preview in !(link.isGrant && preview.listID == listID) }
    }

    func dismissWatch(of listID: ListID) async throws {
        watchedLists.removeAll { $0.id == listID }
    }
}
