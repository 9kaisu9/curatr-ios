import SwiftUI

/// Where a List opens, from home or the List browser: every Entry it holds that hasn't been
/// deleted, newest first — each with its Main Photo, Name and Rating — and Add Entry. Tapping an
/// Entry pushes its own screen, where it is viewed, edited and deleted.
///
/// The Entries can be searched by Name, filtered and sorted (#22), all over what's already been
/// fetched, through an `EntryQuery` that `EntryQueryStore` remembers for this List on this device —
/// so the List reopens exactly as it was left.
///
/// Fetch-on-open, no live sync (#6, #37): the Schema and the Entries load together whenever this
/// screen appears — including on returning from an Entry — and again after Add Entry closes or an
/// Entry is saved or deleted. So a Schema change made elsewhere shows on the next open: a renamed
/// Field reads under its new name, a deleted Field's values are gone, and a Single-Select widened to
/// Multi-Select reads as one.
///
/// A List reached by Watching it shows the same Entries, search, sort and filter as the owner's own
/// (#22); only a view Permission takes Add Entry and editing away (`ListAccess.canEditEntries`).
///
/// Someone else's List can be reported from here (#93). One of the Account's own carries a banner
/// when an operator has acted on it — held it Private, or Quarantined the Account.
struct ListEntriesView<AddEntryContent: View>: View {
    let list: ListSummary
    let repository: SchemaRepository
    let entryRepository: EntryRepository
    let queryStore: EntryQueryStore
    @ViewBuilder let addEntry: (SchemaDraft) -> AddEntryContent

    /// nil until the first load lands, so "still loading" and "no Entries" never look alike.
    @State private var loaded: Loaded?
    @State private var loadErrorMessage: String?
    @State private var isAddingEntry = false
    @State private var openedEntry: Entry?
    @State private var query: EntryQuery
    @State private var isSortingAndFiltering = false
    @State private var isReporting = false
    /// An operator's action on this List, for its owner's banner. Loaded beside the Entries, and
    /// left nil if it can't be: the List is worth showing without it.
    @State private var moderationNotice: ModerationNotice?
    @Environment(\.moderationRepository) private var moderationRepository

    init(
        list: ListSummary,
        repository: SchemaRepository,
        entryRepository: EntryRepository,
        queryStore: EntryQueryStore = EntryQueryStore(),
        @ViewBuilder addEntry: @escaping (SchemaDraft) -> AddEntryContent
    ) {
        self.list = list
        self.repository = repository
        self.entryRepository = entryRepository
        self.queryStore = queryStore
        self.addEntry = addEntry
        _query = State(initialValue: queryStore.query(for: list.id))
    }

    private struct Loaded {
        let schema: SchemaDraft
        let entries: [Entry]
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(CuratrColor.background)
            .navigationTitle(list.details.name)
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query.search, prompt: "Search by Name")
            .onChange(of: query) { queryStore.save(query, for: list.id) }
            .toolbar {
                if let loaded {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { isSortingAndFiltering = true } label: {
                            Image(systemName: isNarrowedOrSorted(under: loaded.schema)
                                ? "line.3.horizontal.decrease.circle.fill"
                                : "line.3.horizontal.decrease.circle")
                        }
                        .accessibilityLabel("Sort and Filter")
                    }
                }
                if !list.access.isOwner {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu {
                            Button("Report List", systemImage: "flag") { isReporting = true }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                        }
                        .accessibilityLabel("More")
                    }
                }
                if list.access.canEditEntries {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { isAddingEntry = true } label: {
                            Image(systemName: "plus")
                        }
                        .accessibilityLabel("Add Entry")
                        .disabled(loaded == nil)
                    }
                }
            }
            .task { await load() }
            .sheet(isPresented: $isAddingEntry, onDismiss: reload) {
                if let loaded {
                    addEntry(loaded.schema)
                }
            }
            .sheet(isPresented: $isReporting) {
                ReportView(subject: .list(list.id), subjectName: list.details.name)
            }
            .sheet(isPresented: $isSortingAndFiltering) {
                if let loaded {
                    EntrySortFilterSheet(query: query, schema: loaded.schema, entries: loaded.entries) { sorts, filters in
                        query.sorts = sorts
                        query.filters = filters
                    }
                }
            }
            .navigationDestination(item: $openedEntry) { entry in
                if let loaded {
                    EntryDetailView(
                        entry: entry,
                        schema: loaded.schema,
                        entryRepository: entryRepository,
                        listID: list.id,
                        canEdit: list.access.canEditEntries,
                        onChanged: reload
                    )
                }
            }
            .alert(
                "Couldn't load this List",
                isPresented: Binding(
                    // The full-screen error below covers a first load that failed; this alert is for
                    // a reload failing over Entries already on screen, which stay put.
                    get: { loadErrorMessage != nil && loaded != nil },
                    set: { if !$0 { loadErrorMessage = nil } }
                )
            ) {
                Button("OK", role: .cancel) { loadErrorMessage = nil }
            } message: {
                Text(loadErrorMessage ?? "")
            }
    }

    @ViewBuilder
    private var content: some View {
        if let loaded {
            ScrollView {
                VStack(spacing: CuratrSpacing.medium) {
                    header
                    let shown = query.apply(to: loaded.entries, schema: loaded.schema)
                    if loaded.entries.isEmpty {
                        noEntries
                    } else if shown.isEmpty {
                        noMatches
                    } else {
                        ForEach(shown) { entry in
                            Button { openedEntry = entry } label: {
                                EntryRow(entry: entry, showsRating: loaded.schema.ratingEnabled)
                            }
                            .buttonStyle(.curatr)
                        }
                    }
                }
                .padding(.horizontal, CuratrSpacing.screenHorizontal)
                .padding(.vertical, CuratrSpacing.large)
            }
            .refreshable { await load() }
        } else if let loadErrorMessage {
            VStack(spacing: CuratrSpacing.medium) {
                Text("Couldn't load this List")
                    .font(.muli(18, bold: true))
                    .foregroundStyle(CuratrColor.black)
                Text(loadErrorMessage)
                    .font(.muli(14))
                    .foregroundStyle(CuratrColor.gray)
                    .multilineTextAlignment(.center)
                CuratrPillButton(title: "Try Again", action: reload)
            }
            .padding(.horizontal, CuratrSpacing.section)
        } else {
            ProgressView()
        }
    }

    private var header: some View {
        VStack(spacing: CuratrSpacing.small) {
            ListIconView(icon: list.details.icon, symbolSize: 32)
                .frame(width: 80, height: 80)
                .overlay(Circle().stroke(CuratrColor.border, lineWidth: 1))
                .clipShape(Circle())
            // A Watched List is someone else's: whose it is leads to their Profile.
            if let owner = list.owner {
                NavigationLink(value: ProfileRoute(handle: owner.handle)) {
                    OwnerLinkLabel(owner: owner)
                }
                .buttonStyle(.curatr)
            }
            if !list.details.description.isEmpty {
                Text(list.details.description)
                    .font(.muli(14))
                    .foregroundStyle(CuratrColor.gray)
                    .multilineTextAlignment(.center)
            }
            if let moderationNotice {
                ModerationBanner(notice: moderationNotice)
                    .padding(.top, CuratrSpacing.small)
            }
        }
        .padding(.bottom, CuratrSpacing.medium)
    }

    private var noEntries: some View {
        VStack(spacing: CuratrSpacing.medium) {
            Text("No Entries yet")
                .font(.muli(18, bold: true))
                .foregroundStyle(CuratrColor.black)
            if list.access.canEditEntries {
                CuratrPillButton(title: "Add Entry") { isAddingEntry = true }
            }
        }
        .padding(.top, CuratrSpacing.large)
    }

    private var noMatches: some View {
        VStack(spacing: CuratrSpacing.medium) {
            Text("No Entries match")
                .font(.muli(18, bold: true))
                .foregroundStyle(CuratrColor.black)
            CuratrPillButton(title: "Clear Search and Filters", filled: false) {
                query.search = ""
                query.filters = []
            }
        }
        .padding(.top, CuratrSpacing.large)
    }

    /// Whether any sort factor or filter is actually in effect — one left over from a Field since
    /// deleted, or from Ratings switched off, doesn't count.
    private func isNarrowedOrSorted(under schema: SchemaDraft) -> Bool {
        let availableKeys = EntrySortKey.available(in: schema)
        return query.sorts.contains { availableKeys.contains($0.key) } || query.filters.contains { $0.applies(to: schema) }
    }

    private func reload() {
        Task { await load() }
    }

    private func load() async {
        do {
            async let schema = repository.load(listID: list.id)
            async let entries = entryRepository.load(listID: list.id)
            loaded = try await Loaded(schema: schema, entries: entries)
            loadErrorMessage = nil
        } catch {
            if let message = error.loadFailureMessage { loadErrorMessage = message }
        }
        if list.access.isOwner, let notices = try? await moderationRepository.loadNotices() {
            moderationNotice = notices.notice(forOwnedList: list.id)
        }
    }
}

/// One Entry in a List's Entry list: Main Photo, Name, and its Rating when the List uses Ratings.
struct EntryRow: View {
    let entry: Entry
    let showsRating: Bool

    var body: some View {
        HStack(spacing: CuratrSpacing.medium) {
            MainPhotoThumbnail(photoID: entry.mainPhoto)
            Text(entry.name)
                .font(.muli(16, bold: true))
                .foregroundStyle(CuratrColor.black)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            if showsRating {
                RatingBadge(rating: entry.rating)
            }
        }
        .contentShape(Rectangle())
    }
}
