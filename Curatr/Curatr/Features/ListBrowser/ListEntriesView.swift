import SwiftUI

/// Where a List opens, from home or the List browser: every Entry it holds that hasn't been
/// deleted, newest first — each with its Main Photo, Name and Rating — and Add Entry. Tapping an
/// Entry pushes its own screen, where it is viewed, edited and deleted.
///
/// The Entries can be searched by Name (and Place name, #138), filtered and sorted (#22), all over
/// what's already been fetched, through an `EntryQuery` that `EntryQueryStore` remembers for this
/// List on this device — so the List reopens exactly as it was left. A sort by distance (#156)
/// follows the phone while this screen is shown, re-sorting once it has moved about 100 m; until
/// there's a fix, or when location access is refused, the remaining sort factors order the List and
/// a notice under the nav bar says why. The search field floats at the foot of the screen.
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
/// "This List's Map", which comes back here as a map, on that Entry with its card open.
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
struct ListEntriesView<AddEntryContent: View>: View {
    let list: ListSummary
    let repository: SchemaRepository
    let entryRepository: EntryRepository
    let queryStore: EntryQueryStore
    /// Add Entry for this Schema, opened on the form or already speaking.
    @ViewBuilder let addEntry: (SchemaDraft, AddEntryStart) -> AddEntryContent
    /// The Account's Voice Entry allowance, for an empty List's free-Voice-Entries line.
    let loadVoiceEntryAllowance: () async -> VoiceEntryAllowance?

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
    /// The Entry the map is to centre on next, from "This List's Map" on its screen.
    @State private var mapFocus: EntryMap.Focus?
    @State private var query: EntryQuery
    /// Shown as a map only while the List uses Places; remembered either way.
    @State private var mode: ListEntriesMode
    @State private var isSortingAndFiltering = false
    @State private var isReporting = false
    /// The List's photo icon, while it's open full screen (`photoViewer`).
    @State private var viewedIcon: PhotoID?
    /// Where the phone is, for a sort by distance. Only ever asked for once Distance is chosen.
    @State private var location = PhoneLocation()
    /// An operator's action on this List, for its owner's banner. Loaded beside the Entries, and
    /// left nil if it can't be: the List is worth showing without it.
    @State private var moderationNotice: ModerationNotice?
    @Environment(\.moderationRepository) private var moderationRepository
    // PROTOTYPE (list hero): which header, where the floating bar ends, and whether the List's Name
    // has scrolled up under it.
    @AppStorage(ListHeroVariant.storageKey) private var heroVariant: ListHeroVariant = .today
    @State private var barBottom: CGFloat = 0
    @State private var nameScrolledAway = false
    @AppStorage(ListHeroVariant.lookKey) private var heroLook: ListHeroLook = .photo
    @AppStorage(ListHeroVariant.fillerKey) private var showsFiller = true

    init(
        list: ListSummary,
        repository: SchemaRepository,
        entryRepository: EntryRepository,
        queryStore: EntryQueryStore = EntryQueryStore(),
        loadVoiceEntryAllowance: @escaping () async -> VoiceEntryAllowance? = { nil },
        @ViewBuilder addEntry: @escaping (SchemaDraft, AddEntryStart) -> AddEntryContent
    ) {
        self.list = list
        self.repository = repository
        self.entryRepository = entryRepository
        self.queryStore = queryStore
        self.addEntry = addEntry
        self.loadVoiceEntryAllowance = loadVoiceEntryAllowance
        _query = State(initialValue: queryStore.query(for: list.id))
        _mode = State(initialValue: queryStore.mode(for: list.id))
    }

    private struct Loaded {
        let schema: SchemaDraft
        let entries: [Entry]
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(CuratrColor.background)
            .onChange(of: query) { queryStore.save(query, for: list.id) }
            .onChange(of: mode) { queryStore.save(mode, for: list.id) }
            .onChange(of: sortsByDistance, initial: true) { followPhone() }
            .onAppear(perform: followPhone)
            .onDisappear { location.stopFollowing() }
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { barBottom = $0 }
            // PROTOTYPE: the clock and battery in whichever of black or white reads over what's
            // behind them — the hero until the bar takes its ground back, then the ground.
            .onChange(of: floatsBar && !nameScrolledAway && heroLook.wantsWhiteStatusBar, initial: true) { _, white in
                PrototypeStatusBar.set(white: white)
            }
            .onDisappear { PrototypeStatusBar.set(white: false) }
            .curatrNavBar(
                list.details.name,
                isFloating: floatsBar,
                isRevealed: nameScrolledAway,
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
                        // Filled in, as the symbol's `.fill` was, while the Entries shown are
                        // narrowed or reordered from the List's own order.
                        background: isQueryActive ? CuratrColor.primaryActive : CuratrColor.lightGray
                    ) { isSortingAndFiltering = true }
                    .accessibilityValue(isQueryActive ? "On" : "")
                }
                if !list.access.isOwner {
                    CuratrMoreMenu(items: [
                        CuratrMenuItem("Report List", systemImage: "flag") { isReporting = true },
                    ])
                }
                if list.access.canEditEntries {
                    CuratrIconButton(systemImage: "plus", accessibilityLabel: "Add Entry") { presentAddEntry(.typing) }
                        .disabled(loaded == nil)
                }
            }
            .task { await load() }
            .curatrSheet(item: $addingEntry, onDismiss: reload) { start in
                if let loaded {
                    addEntry(loaded.schema, start)
                }
            }
            .curatrSheet(isPresented: $isReporting) {
                ReportView(subject: .list(list.id), subjectName: list.details.name)
            }
            .curatrSheet(isPresented: $isSortingAndFiltering) {
                if let loaded {
                    EntrySortFilterSheet(query: query, schema: loaded.schema, entries: loaded.entries, location: location) { sorts, filters in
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
                        onChanged: reload,
                        showOnListMap: { entry in
                            mapFocus = EntryMap.Focus(entry: entry, schema: loaded.schema)
                            mode = .map
                            openedEntry = nil
                        }
                    )
                }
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
                        onOpen: { openedEntry = $0 },
                        onShowList: { mode = .list },
                        onSearchArea: { query.filter(to: $0) }
                    )
                    .overlay(alignment: .top) {
                        Rectangle().fill(CuratrColor.border).frame(height: 1)
                    }
                } else {
                    entryList(loaded)
                }
            }
            // Floating at the foot of the screen, within thumb's reach, over the Entries or the
            // map; an inset, so the last Entry scrolls clear of it and the keyboard lifts it.
            .safeAreaInset(edge: .bottom, spacing: 0) {
                VStack(spacing: CuratrSpacing.small) {
                    #if DEBUG
                    ListHeroPrototypeSwitcher(variant: $heroVariant)
                    #endif
                    CuratrSearchField(prompt: EntryQuery.searchPrompt(for: loaded.schema), text: $query.search)
                        .padding(.horizontal, CuratrSpacing.screenHorizontal)
                }
                .padding(.top, CuratrSpacing.small)
                .padding(.bottom, CuratrSpacing.small)
            }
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
        }
    }

    /// The List shown as a list: its header, then every Entry the query lets through, in its order.
    @ViewBuilder
    private func entryList(_ loaded: Loaded) -> some View {
        if !floatsBar, sortsByDistance, location.coordinate == nil {
            DistanceSortNotice(location: location)
                .padding(.horizontal, CuratrSpacing.screenHorizontal)
                .padding(.top, CuratrSpacing.small)
        }
        ScrollView {
          VStack(spacing: 0) {
            if heroVariant.floatsBar {
                heroHeader
                if sortsByDistance, location.coordinate == nil {
                    DistanceSortNotice(location: location)
                        .padding(.horizontal, CuratrSpacing.screenHorizontal)
                        .padding(.bottom, CuratrSpacing.medium)
                }
            }
            VStack(spacing: CuratrSpacing.medium) {
                if heroVariant == .today {
                    header
                } else if !heroVariant.floatsBar {
                    heroHeader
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
                    }
                }
                if showsFiller { ListHeroFillerRows() }
            }
            .padding(.horizontal, CuratrSpacing.screenHorizontal)
            .padding(.top, heroVariant.floatsBar ? 0 : CuratrSpacing.large)
            .padding(.bottom, CuratrSpacing.large)
          }
        }
        // PROTOTYPE: under a floating bar the hero runs up beneath the status bar, and the bar
        // draws its own line once the Name has gone.
        .ignoresSafeArea(edges: heroVariant.floatsBar ? .top : [])
        .curatrScrollEdgeLine(isEnabled: !heroVariant.floatsBar)
        .refreshable { await load() }
        .scrollDismissesKeyboard(.interactively)
    }

    private var header: some View {
        VStack(spacing: CuratrSpacing.small) {
            // Only a photo opens full screen; a symbol or the placeholder has nothing more to show.
            if let photoID = list.details.icon?.photoID {
                Button { viewedIcon = photoID } label: { icon }
                    .buttonStyle(.curatr)
                    .accessibilityLabel("Open List photo")
                    .photoViewer([photoID], shown: $viewedIcon)
            } else {
                icon
            }
            // A Watched List is someone else's: whose it is leads to their Profile.
            if let owner = list.owner {
                NavigationLink(value: ProfileRoute(handle: owner.handle)) {
                    OwnerLinkLabel(owner: owner)
                }
                .buttonStyle(.curatr)
            }
            if !list.details.description.isEmpty {
                Text(list.details.description)
                    .curatrText(.secondary)
                    .multilineTextAlignment(.center)
            }
            if let moderationNotice {
                ModerationBanner(notice: moderationNotice)
                    .padding(.top, CuratrSpacing.small)
            }
        }
        .padding(.bottom, CuratrSpacing.medium)
    }

    /// PROTOTYPE: the chosen variant's header, opening the List's photo full screen on a tap.
    private var heroHeader: some View {
        ListHeroHeader(
            variant: heroVariant,
            details: list.details,
            owner: list.owner,
            moderationNotice: moderationNotice,
            barBottom: barBottom,
            nameScrolledAway: $nameScrolledAway,
            onOpenPhoto: list.details.icon?.photoID.map { photoID in { viewedIcon = photoID } }
        )
        .photoViewer(list.details.icon?.photoID.map { [$0] } ?? [], shown: $viewedIcon)
    }

    /// PROTOTYPE: the bar floats only over a hero variant's list — never over the map.
    private var floatsBar: Bool {
        heroVariant.floatsBar && loaded != nil && !showsMap
    }

    @ViewBuilder
    private var icon: some View {
        if true {
            ListHeroLookFill(look: heroLook)
                .frame(width: 80, height: 80)
                .overlay(Circle().stroke(CuratrColor.border, lineWidth: 1))
                .clipShape(Circle())
        } else {
            todayIcon
        }
    }

    private var todayIcon: some View {
        ListIconView(
            icon: list.details.icon,
            cardColor: list.details.cardColor,
            fontColor: list.details.fontColor,
            symbolSize: 32
        )
            .frame(width: 80, height: 80)
            .overlay(Circle().stroke(CuratrColor.border, lineWidth: 1))
            .clipShape(Circle())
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
        // Only an empty List says how many Voice Entries are free, so only then is it worth asking.
        if list.access.canEditEntries, loaded?.entries.isEmpty == true {
            voiceEntryAllowance = await loadVoiceEntryAllowance()
        }
        if list.access.isOwner, let notices = try? await moderationRepository.loadNotices() {
            moderationNotice = notices.notice(forOwnedList: list.id)
        }
    }
}

/// Why a List sorted by distance isn't in distance order yet: the phone's location is still being found,
/// couldn't be, or Curatr isn't allowed it — with the way to Settings, the one place that's changed.
/// Meanwhile the List's other sort factors order it.
private struct DistanceSortNotice: View {
    let location: PhoneLocation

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
