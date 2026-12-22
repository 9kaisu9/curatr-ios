import SwiftUI

/// Where a List opens, from home or the List browser: every Entry it holds that hasn't been
/// deleted, newest first — each with its Main Photo, Name and Rating — and Add Entry. Tapping an
/// Entry pushes its own screen, where it is viewed, edited and deleted.
///
/// Shown as a list, it opens on the List itself (`ListHeader`): its photo or card-colour band edge
/// to edge and up under the status bar, with the nav bar's buttons floating over it, and its Name
/// large beneath. The bar takes its title back once the Name has scrolled up under it. Shown as a
/// map, the bar is the ordinary one, title and all.
///
/// The Entries can be searched by Name (and Place name, #138), filtered and sorted (#22), all over
/// what's already been fetched, through an `EntryQuery` that `EntryQueryStore` remembers for this
/// List on this device — so the List reopens exactly as it was left. A sort by distance (#156)
/// follows the phone while this screen is shown, re-sorting once it has moved about 100 m; until
/// there's a fix, or when location access is refused, the remaining sort factors order the List and
/// a notice above the Entries says why. The search field floats at the foot of the screen.
///
/// Fetch-on-open, no live sync (#6, #37): the Schema and the Entries load together whenever this
/// screen appears — including on returning from an Entry — and again after Add Entry closes or an
/// Entry is saved or deleted. So a Schema change made elsewhere shows on the next open: a renamed
/// Field reads under its new name, a deleted Field's values are gone, and a Single-Select widened to
/// Multi-Select reads as one.
///
/// A List that uses Places can be shown as a map instead (#157), by the List / Map button in the nav
/// bar: the same Entries, searched and filtered alike, as pins at their Places (`ListEntriesMap`).
/// Which of the two a List was last left showing is remembered with its query. "Search this area" on
/// the map adds an area filter (#158) that narrows the list just the same. An Entry's own map offers
/// "This List's Map", which comes back here as a map, on that Entry with its card open — or, from an
/// Entry opened through Recent Entries (#228), opens this List that way (`ListOpening.onMap`).
///
/// Add Entry on a List card's long-press opens this List with Add Entry already over it
/// (`ListOpening.addingEntry`), so saving lands on the List with the new Entry in it.
///
/// A List reached by Watching it shows the same Entries, search, sort, filter and map as the owner's
/// own (#22, #157); only a view Permission takes Add Entry and editing away (`ListAccess.canEditEntries`).
///
/// An empty List the Account can add to leads with speaking (#179): "Speak an Entry", a sentence to
/// try built from its own Schema (`VoiceEntrySample`), and — while the Trial Grant is unspent — how
/// many Voice Entries are free, with typing one step behind. Speak opens Add Entry already recording.
///
/// Someone else's List can be reported from here (#93). One of the Account's own carries a banner
/// when an operator has acted on it — held it Private, or Quarantined the Account.
///
/// The "⋯" offers what the List's card long-press does (#233). For the owner: Edit List, after
/// which the List's Name, photo and colours are fetched again with its Entries; Share List; and
/// Delete List, which — from here, or from inside Edit List — goes back to wherever the List was
/// opened from. For a Watcher, under Report List: Leave List or Stop Watching, which goes back too.
///
/// The owner's "⋯" also offers Export to Spreadsheet and Import from Spreadsheet (#250), each
/// opening the paywall first without Curatr Pro. No one else sees either.
///
/// Long-pressing an Entry offers Edit Entry, which opens its screen straight into editing, and
/// Delete Entry (`entryRowMenu`), to anyone who can change the List's Entries.
struct ListEntriesView<AddEntryContent: View>: View {
    let repository: SchemaRepository
    let entryRepository: EntryRepository
    let sharingRepository: SharingRepository
    let queryStore: EntryQueryStore
    /// Add Entry for this Schema, opened on the form or already speaking.
    @ViewBuilder let addEntry: (SchemaDraft, WritingStyle, AddEntryStart) -> AddEntryContent
    /// The Account's Voice Entry allowance, for an empty List's free-Voice-Entries line.
    let loadVoiceEntryAllowance: () async -> VoiceEntryAllowance?

    /// The List as opened, then as fetched again after Edit List.
    @State private var list: ListSummary
    /// nil until the first load lands, so "still loading" and "no Entries" never look alike.
    @State private var loaded: Loaded?
    @State private var loadErrorMessage: String?
    /// The Add Entry being opened, and how it starts: typing, or speaking from "Speak an Entry".
    /// One value, so the sheet and how it starts always arrive together — kept apart, the sheet
    /// could be built from a body that hadn't seen the new start yet, and "Speak an Entry" opened
    /// the form for typing.
    @State private var addingEntry: AddEntryStart?
    @State private var voiceEntryAllowance: VoiceEntryAllowance?
    @State private var openedEntry: Entry?
    /// The Entry being edited, from its row's long-press.
    @State private var editingEntry: Entry?
    @State private var deletingEntry: Entry?
    @State private var isEditingList = false
    /// Set by Edit List's own Delete List, so its closing goes back rather than reloading a List
    /// that's gone.
    @State private var didDeleteList = false
    @State private var isSharingList = false
    @State private var deletingList: ListSummary?
    @State private var leavingList: ListSummary?
    /// The Entry the map is to centre on next, from "This List's Map" on its screen.
    @State private var mapFocus: EntryMap.Focus?
    /// How this List was asked to open, until the first load lands and it can be acted on.
    @State private var pendingOpening: ListOpening
    @State private var query: EntryQuery
    /// Shown as a map only while the List uses Places; remembered either way.
    @State private var mode: ListEntriesMode
    @State private var isSortingAndFiltering = false
    @State private var isReporting = false
    @State private var spreadsheet: SpreadsheetAction?
    /// The List's photo icon, while it's open full screen (`photoViewer`).
    @State private var viewedIcon: PhotoID?
    /// Where the phone is, for a sort by distance. Only ever asked for once Distance is chosen.
    @State private var location = PhoneLocation()
    /// An operator's action on this List, for its owner's banner. Loaded beside the Entries, and
    /// left nil if it can't be: the List is worth showing without it.
    @State private var moderationNotice: ModerationNotice?
    /// Where the floating nav bar ends, and how tall the status bar above it is: what `ListHeader`
    /// lays its picture out against.
    @State private var barBottom: CGFloat = 0
    @State private var statusBarHeight: CGFloat = 0
    /// How far a running refresh holds the page down, which `ListHeader`'s picture stretches over.
    @State private var refreshHold = RefreshHold()
    /// Whether the List's Name has scrolled up under the nav bar, which then shows it instead.
    @State private var isNameUnderBar = false
    /// The map card's Favorite taps, in tap order.
    @State private var favoriteSaves: FavoriteSaves
    @State private var favoriteErrorMessage: String?
    @Environment(\.moderationRepository) private var moderationRepository
    @Environment(\.dismiss) private var dismiss
    @Environment(\.curatrAppearance) private var appearance

    init(
        list: ListSummary,
        repository: SchemaRepository,
        entryRepository: EntryRepository,
        sharingRepository: SharingRepository,
        queryStore: EntryQueryStore = EntryQueryStore(),
        loadVoiceEntryAllowance: @escaping () async -> VoiceEntryAllowance? = { nil },
        opening: ListOpening = .asLeft,
        @ViewBuilder addEntry: @escaping (SchemaDraft, WritingStyle, AddEntryStart) -> AddEntryContent
    ) {
        _list = State(initialValue: list)
        self.repository = repository
        self.entryRepository = entryRepository
        _favoriteSaves = State(initialValue: FavoriteSaves(repository: entryRepository))
        self.sharingRepository = sharingRepository
        self.queryStore = queryStore
        self.addEntry = addEntry
        self.loadVoiceEntryAllowance = loadVoiceEntryAllowance
        _query = State(initialValue: queryStore.query(for: list.id))
        if case .onMap = opening {
            _mode = State(initialValue: .map)
        } else {
            _mode = State(initialValue: queryStore.mode(for: list.id))
        }
        _pendingOpening = State(initialValue: opening)
    }

    private struct Loaded {
        let schema: SchemaDraft
        /// Changed in place only by a Favorite tap on the map, until the next load.
        var entries: [Entry]
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(page.background)
            .onChange(of: query) { queryStore.save(query, for: list.id) }
            // Initial too, so a List opened straight onto its map (`ListOpening.onMap`) is remembered as one.
            .onChange(of: mode, initial: true) { queryStore.save(mode, for: list.id) }
            .onChange(of: sortsByDistance, initial: true) { followPhone() }
            .onAppear(perform: followPhone)
            .onDisappear { location.stopFollowing() }
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { barBottom = $0 }
            .curatrNavBar(
                list.details.name,
                isFloating: floatsBar,
                isRevealed: isNameUnderBar,
                leading: { CuratrBackButton() }
            ) {
                if let loaded, loaded.schema.placesEnabled {
                    CuratrIconButton(
                        systemImage: showsMap ? "list.bullet" : "map",
                        accessibilityLabel: showsMap ? "Show as List" : "Show as Map"
                    ) { mode = showsMap ? .list : .map }
                }
                if let loaded {
                    let isQueryActive = isNarrowedOrSorted(under: loaded.schema)
                    CuratrIconButton(
                        systemImage: "line.3.horizontal.decrease",
                        accessibilityLabel: "Sort and Filter",
                        // On while the Entries shown are narrowed or reordered from the List's
                        // own order.
                        isOn: isQueryActive
                    ) { isSortingAndFiltering = true }
                    .accessibilityValue(isQueryActive ? "On" : "")
                }
                CuratrMoreMenu(items: moreMenuItems)
                if list.access.canEditEntries {
                    CuratrIconButton(systemImage: "plus", accessibilityLabel: "Add Entry") { presentAddEntry(.typing) }
                        .disabled(loaded == nil)
                }
            }
            .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { statusBarHeight = $0 }
            .task { await load() }
            .curatrSheet(item: $addingEntry, onDismiss: reload) { start in
                if let loaded {
                    addEntry(loaded.schema, list.details.writingStyle, start)
                }
            }
            .curatrSheet(isPresented: $isReporting) {
                ReportView(subject: .list(list.id), subjectName: list.details.name)
            }
            .curatrSheet(isPresented: $isEditingList, onDismiss: editListClosed) {
                EditListFlowView(listID: list.id, repository: repository, onDeleted: { didDeleteList = true })
            }
            .curatrSheet(item: $spreadsheet) { action in
                if let loaded {
                    switch action {
                    case .export:
                        CuratrProGate(reason: .spreadsheetExport) {
                            SpreadsheetExportView(listName: list.details.name, schema: loaded.schema, entries: loaded.entries)
                        }
                    case .import:
                        CuratrProGate(reason: .spreadsheetImport) {
                            SpreadsheetImportView(listID: list.id, schema: loaded.schema, entryRepository: entryRepository, onChanged: reload)
                        }
                    }
                }
            }
            .curatrSheet(isPresented: $isSharingList) {
                SharingView(list: list, repository: sharingRepository)
            }
            .deleteListConfirmation($deletingList, repository: repository) { dismiss() }
            .leaveListConfirmation($leavingList, repository: sharingRepository) { dismiss() }
            .deleteEntryConfirmation($deletingEntry, repository: entryRepository, onDeleted: reload)
            .curatrErrorDialog("Couldn't save", message: $favoriteErrorMessage)
            .curatrSheet(isPresented: $isSortingAndFiltering) {
                if let loaded {
                    EntrySortFilterSheet(query: query, schema: loaded.schema, entries: loaded.entries, location: location) { sorts, filters in
                        query.sorts = sorts
                        query.filters = filters
                    }
                }
            }
            .navigationDestination(item: $openedEntry) { entry in
                entryScreen(entry)
            }
            .navigationDestination(item: $editingEntry) { entry in
                entryScreen(entry, startsEditing: true)
            }
            .curatrDialog(
                "Couldn't load this List",
                isPresented: Binding(
                    // The full-screen error below covers a first load that failed; this dialog is for
                    // a reload failing over Entries already on screen, which stay put.
                    get: { loadErrorMessage != nil && loaded != nil },
                    set: { if !$0 { loadErrorMessage = nil } }
                ),
                message: loadErrorMessage,
                actions: [.cancel("OK")]
            )
            // Outside every sheet and destination here, so Add Entry and Edit Entry's Place picker
            // can say a Place on this List is seen by everyone who sees the List (#197).
            .environment(\.isOnPublicList, list.details.visibility == .public)
            // Outside the nav bar, so its ground is the List's too.
            .curatrPage(page)
    }

    /// The List's card colour behind its screen, its ink on it (`ListPalette.page`).
    private var page: CuratrPage { list.details.palette(in: appearance).page }

    @ViewBuilder
    private func entryScreen(_ entry: Entry, startsEditing: Bool = false) -> some View {
        if let loaded {
            EntryDetailView(
                entry: entry,
                schema: loaded.schema,
                entryRepository: entryRepository,
                listID: list.id,
                canEdit: list.access.canEditEntries,
                onChanged: reload,
                showOnListMap: { entry in
                    mapFocus = EntryMap.Focus(entry: entry, schema: loaded.schema)
                    mode = .map
                    openedEntry = nil
                },
                startsEditing: startsEditing
            )
            .curatrPage(page)
        }
    }

    /// What the List's card offers — the owner's Edit, Share and Delete, or a Watcher's Leave List
    /// or Stop Watching — with Report List first on anyone else's.
    private var moreMenuItems: [CuratrMenuItem] {
        let report = list.access.isOwner ? [] : [CuratrMenuItem("Report List", systemImage: "flag") { isReporting = true }]
        let spreadsheets = list.access.offersSpreadsheets && loaded != nil ? [
            CuratrMenuItem("Export to Spreadsheet", systemImage: "tablecells") { spreadsheet = .export },
            CuratrMenuItem("Import from Spreadsheet", systemImage: "square.and.arrow.down") { spreadsheet = .import },
        ] : []
        let actions = list.access.listActions.map { action in
            CuratrMenuItem(action) {
                switch action {
                case .edit: isEditingList = true
                case .share: isSharingList = true
                case .delete: deletingList = list
                case .depart: leavingList = list
                }
            }
        }
        // Delete List stays last, apart from what doesn't destroy anything.
        guard list.access.isOwner, let delete = actions.last else { return report + actions }
        return actions.dropLast() + spreadsheets + [delete]
    }

    @ViewBuilder
    private var content: some View {
        if let loaded {
            VStack(spacing: 0) {
                if showsMap {
                    ListEntriesMap(
                        map: EntryMap(entries: query.apply(to: loaded.entries, schema: loaded.schema), schema: loaded.schema),
                        area: query.area,
                        focus: $mapFocus,
                        showsRating: loaded.schema.ratingEnabled,
                        canEdit: list.access.canEditEntries,
                        onOpen: { openedEntry = $0 },
                        onSetFavorite: setFavorite,
                        onShowList: { mode = .list },
                        onSearchArea: { query.filter(to: $0) }
                    )
                    .overlay(alignment: .top) {
                        CuratrEdgeLine()
                    }
                    // Under the nav bar's ground, with no header of its own to say.
                    .curatrStatusBar(page.statusBar)
                } else {
                    entryList(loaded)
                }
            }
            // Floating at the foot of the screen, within thumb's reach, over the Entries or the
            // map; an inset, so the last Entry scrolls clear of it and the keyboard lifts it.
            .safeAreaInset(edge: .bottom, spacing: 0) {
                CuratrSearchField(prompt: EntryQuery.searchPrompt(for: loaded.schema), text: $query.search)
                    .padding(.horizontal, CuratrSpacing.screenHorizontal)
                    .padding(.top, CuratrSpacing.small)
                    .padding(.bottom, CuratrSpacing.small)
            }
            // What sits on a List keeps light mode's colours in dark mode, to go with the List's own;
            // its ground and the text straight on it keep the screen's page (#289).
            .curatrLightContent()
        } else if let loadErrorMessage {
            VStack(spacing: CuratrSpacing.medium) {
                Text("Couldn't load this List")
                    .curatrText(.sectionTitle)
                Text(loadErrorMessage)
                    .curatrText(.secondary)
                    .multilineTextAlignment(.center)
                CuratrPillButton(title: "Try Again", action: reload)
            }
            .padding(.horizontal, CuratrSpacing.section)
        } else {
            ProgressView()
                .tint(page.text)
        }
    }

    /// The List shown as a list: its header, then every Entry the query lets through, in its order.
    private func entryList(_ loaded: Loaded) -> some View {
        ScrollView {
            VStack(spacing: CuratrSpacing.medium) {
                ListHeader(
                    details: list.details,
                    owner: list.owner,
                    moderationNotice: moderationNotice,
                    barBottom: barBottom,
                    statusBarHeight: statusBarHeight,
                    refreshHold: refreshHold,
                    isNameUnderBar: $isNameUnderBar,
                    onOpenPhoto: { viewedIcon = $0 }
                )
                // Out of the Entries' margins, so the picture runs edge to edge.
                .padding(.horizontal, -CuratrSpacing.screenHorizontal)
                if sortsByDistance, location.coordinate == nil {
                    DistanceSortNotice(location: location)
                }
                let shown = query.apply(to: loaded.entries, schema: loaded.schema, phoneAt: location.coordinate)
                if loaded.entries.isEmpty {
                    noEntries(loaded.schema)
                } else if shown.isEmpty {
                    noMatches
                } else {
                    ForEach(shown) { entry in
                        Button { openedEntry = entry } label: {
                            EntryRow(entry: entry, showsRating: loaded.schema.ratingEnabled)
                        }
                        .buttonStyle(.curatr)
                        .entryRowMenu(
                            canEdit: list.access.canEditEntries,
                            onEdit: { editingEntry = entry },
                            onDelete: { deletingEntry = entry }
                        )
                    }
                }
            }
            .padding(.horizontal, CuratrSpacing.screenHorizontal)
            .padding(.bottom, CuratrSpacing.large)
        }
        // Up under the floating bar and the status bar, which draw over the picture; the bar
        // draws its own line once revealed.
        .ignoresSafeArea(edges: .top)
        .photoViewer(list.details.icon?.photoID.map { [$0] } ?? [], shown: $viewedIcon)
        .refreshable { await load() }
        .onScrollGeometryChange(for: CGFloat.self) { $0.contentInsets.top } action: { refreshHold.inset = $1 }
        .scrollDismissesKeyboard(.interactively)
    }

    private func noEntries(_ schema: SchemaDraft) -> some View {
        VStack(spacing: CuratrSpacing.medium) {
            Text("No Entries yet")
                .curatrText(.sectionTitle)
                .multilineTextAlignment(.center)
            if list.access.canEditEntries {
                Text("Try saying: \u{201C}\(VoiceEntrySample(schema: schema).sentence)\u{201D}")
                    .curatrText(.secondary)
                    .multilineTextAlignment(.center)
                CuratrPillButton(title: "Speak an Entry", fillWidth: true) { presentAddEntry(.speaking) }
                    .padding(.top, CuratrSpacing.small)
                if let line = voiceEntryAllowance?.freeVoiceEntriesLine {
                    Text(line)
                        .curatrText(.caption)
                }
                CuratrPillButton(title: "Type Instead", filled: false, fillWidth: true) { presentAddEntry(.typing) }
            }
        }
        .padding(.horizontal, CuratrSpacing.section)
        .padding(.top, CuratrSpacing.large)
    }

    private func presentAddEntry(_ start: AddEntryStart) {
        addingEntry = start
    }

    private var noMatches: some View {
        VStack(spacing: CuratrSpacing.medium) {
            Text("No Entries match")
                .curatrText(.sectionTitle)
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

    /// Whether the nav bar floats over the List's header: shown as a list, once it has loaded.
    private var floatsBar: Bool {
        loaded != nil && !showsMap
    }

    /// Whether the List is shown as a map — which it can only be while it uses Places.
    private var showsMap: Bool {
        mode == .map && loaded?.schema.placesEnabled == true
    }

    /// Whether the list is shown sorted by distance right now — which it can only be while the List
    /// uses Places, and not on the map, which sort doesn't affect.
    private var sortsByDistance: Bool {
        guard let loaded, loaded.schema.placesEnabled, !showsMap else { return false }
        return query.sorts.contains { $0.key == .distance }
    }

    private func followPhone() {
        if sortsByDistance {
            location.follow()
        } else {
            location.stopFollowing()
        }
    }

    /// A Favorite tapped on the map's card: shown on the card and its pin at once, then saved.
    private func setFavorite(_ isFavorite: Bool, on entryID: EntryID) {
        favoriteSaves.set(
            isFavorite,
            entryID: entryID,
            read: { loaded?.entries.first { $0.id == entryID }?.isFavorite },
            write: { value in
                guard let index = loaded?.entries.firstIndex(where: { $0.id == entryID }) else { return }
                loaded?.entries[index].isFavorite = value
            },
            onFailure: { favoriteErrorMessage = $0.localizedDescription }
        )
    }

    private func reload() {
        Task { await load() }
    }

    /// Back to where the List was opened from if Edit List deleted it; otherwise its Name, photo
    /// and colours fetched again, with its Entries.
    private func editListClosed() {
        guard !didDeleteList else {
            dismiss()
            return
        }
        Task {
            if let details = try? await repository.loadListDetails(listID: list.id) {
                list.details = details
            }
            await load()
        }
    }

    /// The List's identity as it stands now, for someone who can add to it — a Watched List arrives
    /// without its Writing Style, which their Voice Entries follow. A view Permission has no use for
    /// it. Failing leaves what's already held, so this never blocks showing the Entries, and a Watched
    /// List's Voice Entries then run on Just the facts until the next load.
    private func freshDetailsForEditing() async -> ListDetails? {
        guard list.access.canEditEntries else { return nil }
        return try? await repository.loadListDetails(listID: list.id)
    }

    private func load() async {
        do {
            async let schema = repository.load(listID: list.id)
            async let entries = entryRepository.load(listID: list.id)
            async let details = freshDetailsForEditing()
            let fresh = try await Loaded(schema: schema, entries: entries)
            if let details = await details {
                list.details = details
            }
            switch pendingOpening {
            case .asLeft: break
            case let .onMap(entry): mapFocus = EntryMap.Focus(entry: entry, schema: fresh.schema)
            // Checked again here, not only on the card: a Permission can change before the List opens.
            case .addingEntry: if list.access.canEditEntries { presentAddEntry(.typing) }
            case .speakingEntry: if list.access.canEditEntries { presentAddEntry(.speaking) }
            case let .finishingEntry(entry): if list.access.canEditEntries { presentAddEntry(.finishing(entry)) }
            }
            pendingOpening = .asLeft
            loaded = fresh
            loadErrorMessage = nil
        } catch {
            if let message = error.loadFailureMessage { loadErrorMessage = message }
        }
        // Only an empty List says how many Voice Entries are free, so only then is it worth asking.
        if list.access.canEditEntries, loaded?.entries.isEmpty == true {
            voiceEntryAllowance = await loadVoiceEntryAllowance()
        }
        if list.access.isOwner, let notices = try? await moderationRepository.loadNotices() {
            moderationNotice = notices.notice(forOwnedList: list.id)
        }
    }
}

/// How a List's Entries open: as the List was last left, as a map on one Entry ("This List's Map"
/// from a Recent Entry, #228), or with Add Entry over them (a List card's long-press).
enum ListOpening: Hashable {
    case asLeft
    case onMap(Entry)
    case addingEntry
    /// With Add Entry over them, going straight on to Voice Entry (#234).
    case speakingEntry
    /// With Add Entry over them, filled in with what Siri heard (#234).
    case finishingEntry(EntryDraft)
}

/// What's pushed to open a List some way other than as it was left — which a plain `ListSummary`
/// push does.
struct ListRoute: Hashable {
    let list: ListSummary
    let opening: ListOpening
}

/// Why a List sorted by distance isn't in distance order yet: the phone's location is still being found,
/// couldn't be, or Curatr isn't allowed it — with the way to Settings, the one place that's changed.
/// Meanwhile the List's other sort factors order it.
private struct DistanceSortNotice: View {
    let location: PhoneLocation

    @Environment(\.curatrPage) private var page

    var body: some View {
        HStack(alignment: .center, spacing: CuratrSpacing.medium) {
            switch location.access {
            case .refused:
                VStack(alignment: .leading, spacing: CuratrSpacing.xs) {
                    Text("Distance needs your location")
                        .curatrText(.rowTitle)
                    Text("Allow it in Settings to sort by distance.")
                        .curatrText(.caption)
                }
                Spacer(minLength: 0)
                OpenSettingsButton()
            case .undecided, .allowed:
                if location.didFail {
                    Text("Couldn't find your location to sort by distance.")
                        .curatrText(.caption)
                } else {
                    ProgressView()
                        .tint(page.text)
                    Text("Finding your location to sort by distance…")
                        .curatrText(.caption)
                }
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
    }
}

/// One Entry in a List's Entry list: Main Photo, Name, and at the end its Rating when the List
/// uses Ratings, with the Favorite mark on a Favorite right beside it — away from the Name, so it
/// can't be read as part of it.
struct EntryRow: View {
    let entry: Entry
    let showsRating: Bool

    var body: some View {
        HStack(spacing: CuratrSpacing.medium) {
            MainPhotoThumbnail(photoID: entry.mainPhoto)
            Text(entry.name)
                .curatrText(.rowTitle)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            EntryRowMarks(isFavorite: entry.isFavorite, showsRating: showsRating, rating: entry.rating)
        }
        .contentShape(Rectangle())
    }
}

extension View {
    /// An Entry row's long-press: Edit Entry and Delete Entry, wherever the row is — a List's own
    /// screen, home's Recent Entries, the Recent Entries screen. Nothing for someone who can't
    /// change the Entry's List.
    func entryRowMenu(canEdit: Bool, onEdit: @escaping () -> Void, onDelete: @escaping () -> Void) -> some View {
        curatrLongPressMenu(items: canEdit ? [
            CuratrMenuItem("Edit Entry", systemImage: "pencil", action: onEdit),
            CuratrMenuItem("Delete Entry", systemImage: "trash", role: .destructive, action: onDelete),
        ] : [])
    }

    /// Confirms deleting `entry` from a row's menu, then deletes it and calls `onDeleted` — or says
    /// why it couldn't.
    func deleteEntryConfirmation(
        _ entry: Binding<Entry?>,
        repository: EntryRepository,
        onDeleted: @escaping () -> Void
    ) -> some View {
        modifier(DeleteEntryConfirmation(entry: entry, repository: repository, onDeleted: onDeleted))
    }
}

private struct DeleteEntryConfirmation: ViewModifier {
    @Binding var entry: Entry?
    let repository: EntryRepository
    let onDeleted: () -> Void

    @State private var errorMessage: String?

    func body(content: Content) -> some View {
        content
            .curatrActionSheet(
                presenting: $entry,
                title: { "Delete \u{201C}\($0.name)\u{201D}?" },
                message: { _ in "It will be removed from its List." },
                actions: { entry in
                    [CuratrDialogAction("Delete Entry", role: .destructive) { delete(entry) }]
                }
            )
            .curatrErrorDialog("Couldn't delete", message: $errorMessage)
    }

    private func delete(_ entry: Entry) {
        Task {
            do {
                try await repository.delete(entryID: entry.id)
                onDeleted()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

/// Export to Spreadsheet or Import from Spreadsheet, opened from the owner's "⋯" (#250).
private enum SpreadsheetAction: Identifiable {
    case export
    case `import`

    var id: Self { self }
}
