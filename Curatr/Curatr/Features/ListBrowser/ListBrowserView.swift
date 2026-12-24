import SwiftUI

/// Every List the Account owns, newest first, pushed from home's "Lists ›" — the whole catalogue
/// home only previews, and where searching Lists will live once it exists. The Lists it Watches sit
/// beneath its own, dead tiles included, so they need no screen of their own. Owning none, it offers
/// the Starters instead (#179) — above any Lists it Watches.
///
/// Loads its own Lists rather than borrowing home's, fetch-on-open like everything else (#6). A
/// List's Entries are reached through the `NavigationStack` `HomeView` owns, which registers that
/// destination.
struct ListBrowserView: View {
    let repository: SchemaRepository
    let sharingRepository: SharingRepository

    /// nil until the first load lands, so "still loading" and "no Lists" never look alike.
    @State private var lists: [ListSummary]?
    @State private var watchedLists: [WatchedList] = []
    @State private var loadErrorMessage: String?
    @State private var dismissErrorMessage: String?
    @State private var newList: NewListStart?
    @State private var editingList: ListSummary?
    @State private var sharingList: ListSummary?
    @State private var deletingList: ListSummary?
    @State private var leavingList: ListSummary?

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(CuratrColor.background)
            .curatrNavBar("Lists") {
                NewListButton(newList: $newList)
            }
            .task { await load() }
            .createListSheet($newList, repository: repository, onDismiss: reload)
            .curatrSheet(item: $editingList, onDismiss: reload) { list in
                EditListFlowView(listID: list.id, repository: repository)
            }
            .curatrSheet(item: $sharingList) { list in
                SharingView(list: list, repository: sharingRepository)
            }
            .deleteListConfirmation($deletingList, repository: repository, onDeleted: reload)
            .leaveListConfirmation($leavingList, repository: sharingRepository, onLeft: reload)
            .curatrErrorDialog("Couldn't remove this List", message: $dismissErrorMessage)
            .curatrDialog(
                "Couldn't load your Lists",
                isPresented: Binding(
                    get: { loadErrorMessage != nil && lists != nil },
                    set: { if !$0 { loadErrorMessage = nil } }
                ),
                message: loadErrorMessage,
                actions: [.cancel("OK")]
            )
    }

    @ViewBuilder
    private var content: some View {
        if let lists {
            ScrollView {
                VStack(alignment: .leading, spacing: CuratrSpacing.section) {
                    if lists.isEmpty {
                        StartersView { newList = $0 }
                    } else {
                        ListGrid(
                            lists: lists,
                            onEdit: { editingList = $0 },
                            onShare: { sharingList = $0 },
                            onDelete: { deletingList = $0 }
                        )
                    }
                    WatchingSection(watchedLists: watchedLists, onDismiss: dismissWatch, onLeave: { leavingList = $0 })
                }
                .padding(.horizontal, CuratrSpacing.screenHorizontal)
                .padding(.vertical, CuratrSpacing.large)
            }
            .curatrScrollEdgeLine()
            .refreshable { await load() }
        } else if let loadErrorMessage {
            ListsLoadErrorView(message: loadErrorMessage, onRetry: reload)
        } else {
            ProgressView()
        }
    }

    private func reload() {
        Task { await load() }
    }

    private func load() async {
        do {
            async let ownedLists = repository.loadOwnedLists()
            async let watched = sharingRepository.loadWatchedLists()
            (lists, watchedLists) = try await (ownedLists, watched)
            loadErrorMessage = nil
        } catch {
            if let message = error.loadFailureMessage { loadErrorMessage = message }
        }
    }

    private func dismissWatch(_ listID: ListID) {
        Task {
            do {
                try await sharingRepository.dismissWatch(of: listID)
                await load()
            } catch {
                dismissErrorMessage = error.localizedDescription
            }
        }
    }
}

/// The round "+" that opens New List, in home's header and the List browser's nav bar alike. A tap
/// opens a blank Create List; a long-press opens the Starters first (#179), so an Account with Lists
/// can still begin from one without blank creation costing a tap more.
struct NewListButton: View {
    @Binding var newList: NewListStart?

    @State private var isBrowsingStarters = false

    var body: some View {
        CuratrIconButton(systemImage: "plus", accessibilityLabel: "New List") {
            newList = .scratch
        }
        // Off while the Starters are up, so the finger lifting after the long-press doesn't open a
        // blank Create List as well.
        .disabled(isBrowsingStarters)
        .simultaneousGesture(LongPressGesture(minimumDuration: 0.4).onEnded { _ in
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            isBrowsingStarters = true
        })
        .accessibilityAction(named: "New List from a Starter") { isBrowsingStarters = true }
        .starterGallerySheet(isPresented: $isBrowsingStarters) { newList = NewListStart(starter: $0) }
    }
}

/// A first load that failed, with nothing yet on screen to fall back to — Lists by default. With no
/// `onRetry` it offers none, for a failure trying again can't change.
struct ListsLoadErrorView: View {
    var title = "Couldn't load your Lists"
    let message: String
    let onRetry: (() -> Void)?

    var body: some View {
        VStack(spacing: CuratrSpacing.medium) {
            Text(title)
                .curatrText(.sectionTitle)
            Text(message)
                .curatrText(.secondary)
                .multilineTextAlignment(.center)
            if let onRetry {
                CuratrPillButton(title: "Try Again", action: onRetry)
            }
        }
        .padding(.horizontal, CuratrSpacing.section)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
