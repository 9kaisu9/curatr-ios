import SwiftUI

/// Where the app opens once signed in: a glance at recent activity, not a catalogue. The Entries
/// most recently added or changed across every List sit above a handful of Lists, and each
/// section's title leads, via its chevron, to the full screen behind it — "Lists ›" to the List
/// browser, which owns showing every List. Recent Entries is left out until there is one.
///
/// Fetch-on-open, no live sync (#6): Lists and recent Entries load whenever this screen appears — including on
/// returning from anything pushed over it — and again after a create/edit sheet closes, or
/// `refreshID` changes. The Lists the Account Watches sit beneath its own, dead tiles included.
///
/// The profile button at the top right, the Account's picture or the default icon, leads to its own
/// Profile (CONTEXT.md, Profile).
///
/// An Account that owns no Lists sees the Starters where its Lists would be (#179), above any it
/// Watches. Saving a new List,
/// from here or anywhere pushed on top, opens it (`openList`).
///
/// A Quarantined Account sees why beneath the header: the Report's category and where to ask.
///
/// Owns the app's one `NavigationStack`, so every destination — the List browser, a List's
/// Entries, a Profile — is registered here and reachable from anywhere pushed on top. What a List opens into
/// is `entriesDestination`'s business.
struct HomeView<EntriesDestination: View>: View {
    let repository: SchemaRepository
    let entryRepository: EntryRepository
    let sharingRepository: SharingRepository
    /// Bumped by whoever learns the Account's Lists changed out from under this screen — a Watch
    /// landing from a link — to refetch without a reappearance.
    var refreshID = 0
    /// A List for Siri to open (#234), taken as soon as nothing here is presented over it.
    @Binding var routeFromSiri: ListRoute?
    @ViewBuilder let entriesDestination: (ListSummary, ListOpening) -> EntriesDestination

    /// How many Lists home shows before "Lists ›" takes over: two rows of the grid. Newest first
    /// for now — "most recently used" needs activity this app doesn't record yet (#84's Entries).
    private static var homeListCount: Int { 4 }

    /// How many recent Entries home shows before "Recent Entries ›" takes over.
    private static var homeRecentEntryCount: Int { 3 }

    /// nil until the first load lands, so "still loading" and "no Lists" never look alike.
    @State private var lists: [ListSummary]?
    @State private var watchedLists: [WatchedList] = []
    @State private var recentEntries: [RecentEntry] = []
    @State private var loadErrorMessage: String?
    @State private var newList: NewListStart?
    /// The stack's path, so a List just created can be pushed from code, not only by a tap.
    @State private var path = NavigationPath()
    @State private var editingList: ListSummary?
    @State private var sharingList: ListSummary?
    @State private var deletingList: ListSummary?
    @State private var leavingList: ListSummary?
    /// A recent Entry being edited, or deleted, from its row's long-press.
    @State private var editingRecent: RecentEntry?
    @State private var deletingEntry: Entry?
    /// The Account's own Profile, for the profile button's picture. nil until it loads, or if it
    /// can't — the button shows the default icon then, and the rest of home is unaffected.
    @State private var ownProfile: Profile?
    @Environment(\.profileRepository) private var profileRepository
    /// Quarantine's banner, when the Account is in it. Loaded beside the Lists and left nil if it
    /// can't be, like the profile picture.
    @State private var accountNotice: ModerationNotice?
    @Environment(\.moderationRepository) private var moderationRepository

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                // A row above, not an inset, so nothing scrolls on up behind it: the content
                // ends at its bottom, with the scroll-edge line once something's beneath it.
                header
                if let accountNotice {
                    ModerationBanner(notice: accountNotice)
                        .padding(.horizontal, CuratrSpacing.screenHorizontal)
                        .padding(.top, CuratrSpacing.large)
                }
                content
            }
            .background(CuratrColor.background)
            .toolbar(.hidden, for: .navigationBar)
            .task(id: refreshID) { await load() }
            .navigationDestination(for: HomeRoute.self) { route in
                switch route {
                case .allLists:
                    ListBrowserView(repository: repository, sharingRepository: sharingRepository)
                case .recentEntries:
                    RecentEntriesView(schemaRepository: repository, entryRepository: entryRepository)
                case .ownProfile:
                    OwnProfileView(onSaved: { ownProfile = $0 })
                }
            }
            .navigationDestination(for: ProfileRoute.self) { route in
                ProfileView(
                    handle: route.handle, sharingRepository: sharingRepository, isSignedIn: true, onWatched: reload
                )
            }
            .navigationDestination(for: OpenedRecentEntry.self) { opened in
                RecentEntryDestination(
                    recent: opened.recent,
                    schemaRepository: repository,
                    entryRepository: entryRepository,
                    onChanged: reload,
                    showOnListMap: { entry in
                        // In the Entry's place, so Back goes to wherever the Entry was opened from.
                        path.removeLast()
                        path.append(ListRoute(list: opened.list, opening: .onMap(entry)))
                    }
                )
            }
            .navigationDestination(for: ListSummary.self) { list in
                entriesDestination(list, .asLeft)
            }
            .navigationDestination(for: ListRoute.self) { route in
                entriesDestination(route.list, route.opening)
            }
            .navigationDestination(item: $editingRecent) { recent in
                RecentEntryDestination(
                    recent: recent,
                    schemaRepository: repository,
                    entryRepository: entryRepository,
                    onChanged: reload,
                    startsEditing: true
                )
            }
            .deleteEntryConfirmation($deletingEntry, repository: entryRepository, onDeleted: reload)
        }
        .createListSheet($newList, repository: repository, onDismiss: reload)
        .curatrSheet(item: $editingList, onDismiss: reload) { list in
            EditListFlowView(listID: list.id, repository: repository)
        }
        .curatrSheet(item: $sharingList) { list in
            SharingView(list: list, repository: sharingRepository)
        }
        .deleteListConfirmation($deletingList, repository: repository, onDeleted: reload)
        .leaveListConfirmation($leavingList, repository: sharingRepository, onLeft: reload)
        .curatrDialog(
            "Couldn't load your Lists",
            isPresented: Binding(
                // The full-screen error below covers a first load that failed; this dialog is for a
                // reload failing over Lists already on screen, which stay put.
                get: { loadErrorMessage != nil && lists != nil },
                set: { if !$0 { loadErrorMessage = nil } }
            ),
            message: loadErrorMessage,
            actions: [.cancel("OK")]
        )
        .onChange(of: routeToOpen, initial: true) { _, route in
            guard let route else { return }
            routeFromSiri = nil
            // Afresh, closing whatever was open on the screens it replaces.
            path = NavigationPath()
            path.append(route)
        }
        .onChange(of: editableLists) { CuratrShortcuts.updateAppShortcutParameters() }
        // Outermost, so both the stack's screens and the sheets above reach it.
        .environment(\.openList) { path.append($0) }
        .environment(\.addEntryToList) { path.append(ListRoute(list: $0, opening: .addingEntry)) }
    }

    /// The wordmark rather than a title: home is where the app opens, so naming the screen tells no
    /// one anything. Signing out is the Profile's business.
    private var header: some View {
        HStack {
            Image("Wordmark")
                .resizable()
                .scaledToFit()
                .frame(height: 32)
                .accessibilityLabel("Curatr")
                .accessibilityAddTraits(.isHeader)
            Spacer()
            NewListButton(newList: $newList)
            NavigationLink(value: HomeRoute.ownProfile) {
                ProfilePictureView(picture: ownProfile?.picture, size: 40)
                    // Still the picture's circle, but raised: here it's a button.
                    .curatrElevation(.pressable)
            }
            .buttonStyle(.curatr)
            .accessibilityLabel("Your Profile")
        }
        .padding(.horizontal, CuratrSpacing.screenHorizontal)
        .padding(.top, CuratrSpacing.large)
        .padding(.bottom, CuratrSpacing.medium)
    }

    @ViewBuilder
    private var content: some View {
        if let lists {
            if lists.isEmpty && watchedLists.isEmpty {
                ScrollView {
                    StartersView { newList = $0 }
                        .padding(.horizontal, CuratrSpacing.screenHorizontal)
                        .padding(.vertical, CuratrSpacing.large)
                }
                // Under the header, with a line once something's beneath it, as on every other screen.
                .curatrScrollEdgeLine()
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: CuratrSpacing.section) {
                        let recentRows = pairRecentEntries(recentEntries, with: lists)
                        if !recentRows.isEmpty {
                            VStack(alignment: .leading, spacing: CuratrSpacing.medium) {
                                SectionHeaderLink(title: "Recent Entries", route: .recentEntries)
                                VStack(spacing: CuratrSpacing.medium) {
                                    ForEach(recentRows, id: \.recent.id) { row in
                                        RecentEntryRow(
                                            recent: row.recent,
                                            list: row.list,
                                            onEdit: { editingRecent = row.recent },
                                            onDelete: { deletingEntry = row.recent.entry }
                                        )
                                    }
                                }
                            }
                        }
                        if lists.isEmpty {
                            StartersView { newList = $0 }
                        } else {
                            VStack(alignment: .leading, spacing: CuratrSpacing.medium) {
                                SectionHeaderLink(title: "Lists", route: .allLists)
                                ListGrid(
                                    lists: Array(lists.prefix(Self.homeListCount)),
                                    onEdit: { editingList = $0 },
                                    onShare: { sharingList = $0 },
                                    onDelete: { deletingList = $0 }
                                )
                            }
                        }
                        WatchingSection(watchedLists: watchedLists, onDismiss: dismissWatch, onLeave: { leavingList = $0 })
                    }
                    .padding(.horizontal, CuratrSpacing.screenHorizontal)
                    .padding(.vertical, CuratrSpacing.large)
                }
                // Under the header, with a line once something's beneath it, as on every other screen.
                .curatrScrollEdgeLine()
                .refreshable { await load() }
            }
        } else if let loadErrorMessage {
            ListsLoadErrorView(message: loadErrorMessage, onRetry: reload)
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// `routeFromSiri`, once no sheet of home's own is up, which would keep Add Entry from showing and
    /// may hold a half-made List.
    private var routeToOpen: ListRoute? {
        newList == nil && editingList == nil && sharingList == nil ? routeFromSiri : nil
    }

    /// The Lists Siri can add to, so it learns their names again when one changes.
    private var editableLists: [String] {
        EditableLists(owned: lists ?? [], watched: watchedLists).all.map { "\($0.id.rawValue) \($0.details.name)" }
    }

    private func reload() {
        Task { await load() }
    }

    private func load() async {
        do {
            async let ownedLists = repository.loadOwnedLists()
            async let watched = sharingRepository.loadWatchedLists()
            async let recent = entryRepository.loadRecent(limit: Self.homeRecentEntryCount)
            (lists, watchedLists, recentEntries) = try await (ownedLists, watched, recent)
            loadErrorMessage = nil
        } catch {
            if let message = error.loadFailureMessage { loadErrorMessage = message }
        }
        if let profile = try? await profileRepository.loadOwnProfile().profile {
            ownProfile = profile
        }
        if let notices = try? await moderationRepository.loadNotices() {
            accountNotice = notices.accountNotice
        }
    }

    private func dismissWatch(_ listID: ListID) {
        Task {
            do {
                try await sharingRepository.dismissWatch(of: listID)
                await load()
            } catch {
                loadErrorMessage = error.localizedDescription
            }
        }
    }
}

/// The full screens home's section titles lead to.
enum HomeRoute: Hashable {
    case allLists
    case recentEntries
    case ownProfile
}

/// A section title that is also the way into everything behind it — "Lists ›" — the App Store's
/// pattern for a preview section with a full screen behind it.
private struct SectionHeaderLink: View {
    let title: String
    let route: HomeRoute

    var body: some View {
        NavigationLink(value: route) {
            HStack(spacing: CuratrSpacing.xs) {
                Text(title)
                    .curatrText(.screenTitle)
                Image(systemName: "chevron.right")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(CuratrColor.secondaryText)
            }
            .foregroundStyle(CuratrColor.text)
        }
        .buttonStyle(.curatr)
    }
}
