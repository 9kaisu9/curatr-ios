import SwiftUI

/// Pairs each recent Entry with the List it is in, from the Lists already loaded alongside it. An
/// Entry whose List isn't among them — one that disappeared between the two fetches — is left out
/// rather than shown without its List.
func pairRecentEntries(_ recent: [RecentEntry], with lists: [ListSummary]) -> [(recent: RecentEntry, list: ListSummary)] {
    let listsByID = Dictionary(lists.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    return recent.compactMap { recent in
        listsByID[recent.listID].map { (recent, $0) }
    }
}

/// What a Recent Entry's row pushes: the Entry, and the List it is in — which "This List's Map" on
/// the Entry's screen opens.
struct OpenedRecentEntry: Hashable {
    let recent: RecentEntry
    let list: ListSummary
}

/// What "This List's Map" from a Recent Entry pushes in place of the Entry's screen (#228): its List,
/// shown as a map, on that Entry.
struct ListMapRoute: Hashable {
    let list: ListSummary
    let entry: Entry
}

/// One of home's Recent Entries: its Main Photo, Name, which List it is in, and its Rating when it
/// has one. Tapping it opens
/// the Entry, through the `OpenedRecentEntry` destination `HomeView` registers.
struct RecentEntryRow: View {
    let recent: RecentEntry
    let list: ListSummary

    var body: some View {
        NavigationLink(value: OpenedRecentEntry(recent: recent, list: list)) {
            HStack(spacing: CuratrSpacing.medium) {
                MainPhotoThumbnail(photoID: recent.entry.mainPhoto)
                VStack(alignment: .leading, spacing: 2) {
                    Text(recent.entry.name)
                        .curatrText(.rowTitle)
                        .lineLimit(1)
                    Text(list.details.name)
                        .curatrText(.caption)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                EntryRowMarks(
                    isFavorite: recent.entry.isFavorite,
                    showsRating: recent.entry.rating != nil,
                    rating: recent.entry.rating
                )
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.curatr)
    }
}

/// Behind home's "Recent Entries ›": more of the Account's recently added or changed Entries than
/// home has room for. Loads its own, fetch-on-open like everything else (#6).
struct RecentEntriesView: View {
    let schemaRepository: SchemaRepository
    let entryRepository: EntryRepository

    private static var limit: Int { 50 }

    /// nil until the first load lands, so "still loading" and "nothing recent" never look alike.
    @State private var rows: [(recent: RecentEntry, list: ListSummary)]?
    @State private var loadErrorMessage: String?

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(CuratrColor.background)
            .curatrNavBar("Recent Entries")
            .task { await load() }
    }

    @ViewBuilder
    private var content: some View {
        if let rows {
            if rows.isEmpty {
                Text("Entries you add or change will show here.")
                    .curatrText(.secondary)
            } else {
                ScrollView {
                    VStack(spacing: CuratrSpacing.medium) {
                        ForEach(rows, id: \.recent.id) { row in
                            RecentEntryRow(recent: row.recent, list: row.list)
                        }
                    }
                    .padding(.horizontal, CuratrSpacing.screenHorizontal)
                    .padding(.vertical, CuratrSpacing.large)
                }
                .curatrScrollEdgeLine()
                .refreshable { await load() }
            }
        } else if let loadErrorMessage {
            ListsLoadErrorView(title: "Couldn't load your Entries", message: loadErrorMessage) { Task { await load() } }
        } else {
            ProgressView()
        }
    }

    private func load() async {
        do {
            async let lists = schemaRepository.loadOwnedLists()
            async let recent = entryRepository.loadRecent(limit: Self.limit)
            rows = try await pairRecentEntries(recent, with: lists)
            loadErrorMessage = nil
        } catch {
            if let message = error.loadFailureMessage { loadErrorMessage = message }
        }
    }
}

/// Opens a recent Entry from home, which — unlike the Entry list — has no Schema in hand: loads its
/// List's Schema first, fresh on open (#37), then shows the Entry's own screen against it.
struct RecentEntryDestination: View {
    let recent: RecentEntry
    let schemaRepository: SchemaRepository
    let entryRepository: EntryRepository
    var onChanged: () -> Void = {}
    /// Leaves this screen for the Entry's List shown as a map, on the Entry — "This List's Map".
    var showOnListMap: (Entry) -> Void = { _ in }

    @State private var schema: SchemaDraft?
    @State private var loadErrorMessage: String?

    var body: some View {
        Group {
            if let schema {
                EntryDetailView(
                    entry: recent.entry,
                    schema: schema,
                    entryRepository: entryRepository,
                    listID: recent.listID,
                    onChanged: onChanged,
                    showOnListMap: schema.placesEnabled ? showOnListMap : nil
                )
            } else {
                Group {
                    if let loadErrorMessage {
                        ListsLoadErrorView(title: "Couldn't open this Entry", message: loadErrorMessage) { Task { await load() } }
                    } else {
                        ProgressView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(CuratrColor.background)
                // Entry detail's bar, drawn while its Schema loads, so the system's never shows first.
                .curatrNavBar(recent.entry.name)
            }
        }
        .task { await load() }
    }

    private func load() async {
        guard schema == nil else { return }
        do {
            schema = try await schemaRepository.load(listID: recent.listID)
            loadErrorMessage = nil
        } catch {
            if let message = error.loadFailureMessage { loadErrorMessage = message }
        }
    }
}
