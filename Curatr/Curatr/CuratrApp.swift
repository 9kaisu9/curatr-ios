import SwiftUI

@main
struct CuratrApp: App {
    @State private var authSessionStore = AuthSessionStore(client: SupabaseConfig.client)
    /// A grant-link or Share Link the app was just opened with, shown over whichever root is up.
    @State private var openedLink: OpenedLink?
    /// A link someone chose to Watch while signed out, Watched as soon as sign-in lands.
    @State private var linkToWatchAfterSignIn: SharingLink?
    /// A Profile link the app was just opened with, shown over whichever root is up.
    @State private var openedProfile: ProfileLink?
    /// Signed out, opening a link needs no Account at all (ADR-0004), so this one sends only the
    /// anon key.
    @State private var signedOutSharingRepository: SharingRepository = {
        #if REAL_BACKEND
        SupabaseSharingRepository(accountSession: nil)
        #else
        FakeSharingRepository()
        #endif
    }()
    /// Signed out, there's no Account to sign Photo URLs for, so a signed-out sheet's profile
    /// pictures show as their placeholders — a link's preview signs its own Photos by the link
    /// (`SharingRepository.photoStore(for:)`) — but `PhotoImage` still needs these to draw one.
    @State private var signedOutPhotoUploads = PhotoUploads(store: FakePhotoStore())
    /// Signed out, a Profile is as readable as on the web.
    @State private var signedOutProfileRepository: ProfileRepository = {
        #if REAL_BACKEND
        SupabaseProfileRepository(accountSession: nil)
        #else
        FakeProfileRepository()
        #endif
    }()

    init() {
        CuratrProgressViewStyle.tintRefreshControls()
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if let accountSession = authSessionStore.accountSession {
                    SignedInRootView(
                        accountSession: accountSession,
                        openedLink: $openedLink,
                        openedProfile: $openedProfile,
                        linkToWatchAfterSignIn: $linkToWatchAfterSignIn
                    )
                    .environment(\.signOut) { await authSessionStore.signOut() }
                    .environment(\.requestAccountDeletion) { try await authSessionStore.requestAccountDeletion() }
                } else {
                    SignInView(store: authSessionStore)
                        .curatrSheet(item: $openedLink) { opened in
                            SharedListPreviewView(
                                link: opened.link,
                                repository: signedOutSharingRepository,
                                isSignedIn: false,
                                onSignInToWatch: { linkToWatchAfterSignIn = opened.link }
                            )
                        }
                        .curatrSheet(item: $openedProfile) { opened in
                            ProfileSheet(handle: opened.handle, sharingRepository: signedOutSharingRepository, isSignedIn: false)
                        }
                        .environment(signedOutPhotoUploads)
                        .environment(\.photoStore, FakePhotoStore())
                        .environment(\.profileRepository, signedOutProfileRepository)
                }
            }
            .onOpenURL { url in
                if let opening = SharingLink.opening(url) {
                    // Signed out, a Watch link opens like any other and offers "Sign In to Watch".
                    openedLink = OpenedLink(link: opening.link, watchOnOpen: opening.watchOnOpen)
                } else if let link = ProfileLink(url: url) {
                    openedProfile = link
                }
            }
            // So a screen can set the status bar's colour over its own picture (a List's photo).
            .onAppear { StatusBarHost.install() }
            .progressViewStyle(.curatr)
            #if DEBUG
            .overlay(alignment: .bottom) { ProtoPaletteSwitcher() }
            #endif
        }
    }
}

/// A link being shown, and whether to Watch it as soon as it opens — the case after a signed-out
/// "Sign In to Watch".
struct OpenedLink: Identifiable {
    let id = UUID()
    let link: SharingLink
    var watchOnOpen = false
}

/// The signed-in app: home, and the one place each backend-facing dependency is
/// chosen — real under `REAL_BACKEND` (see the `Curatr (Real Backend)` scheme), fake everywhere
/// else, per #65's acceptance criteria that Simulator/UI work defaults to the fake.
private struct SignedInRootView: View {
    /// Held in `@State`, like the rest, so a re-render can't swap in a fresh fake and lose the
    /// Lists created against the old one.
    @State private var schemaRepository: SchemaRepository
    @State private var entryRepository: EntryRepository
    @State private var sharingRepository: SharingRepository
    @State private var profileRepository: ProfileRepository
    @State private var moderationRepository: ModerationRepository
    @Binding private var openedLink: OpenedLink?
    @Binding private var openedProfile: ProfileLink?
    @Binding private var linkToWatchAfterSignIn: SharingLink?
    /// Bumped when a Watch lands from a link, so home refetches the Account's Lists.
    @State private var listsRefreshID = 0
    /// State rather than a constant, as `photoImageCache` is: both are caches, and this view's
    /// init runs again whenever its parent redraws, which would otherwise start them empty.
    @State private var photoStore: PhotoStore
    @State private var photoImageCache = PhotoImageCache()
    /// App-wide rather than per screen: a Photo's upload outlives the screen that started it.
    @State private var photoUploads: PhotoUploads
    private let entryExtractor: EntryExtractor
    private let transcriber: Transcriber
    /// Always the real on-device implementation, in every build configuration — unlike
    /// `transcriber`, this doesn't depend on a backend at all, so there's no fake counterpart.
    /// Under `REAL_BACKEND` it also queues what it transcribes for `transcriptStore` (#98).
    private let fallbackTranscriber: Transcriber
    /// Where the on-device fallback's queued transcripts drain to. `nil` on the fakes, which keep
    /// no transcripts at all, so there the fallback queues nothing either.
    private let transcriptStore: VoiceEntryTranscriptStore?
    private let transcriptOutbox = VoiceEntryTranscriptOutbox.shared
    @Environment(\.scenePhase) private var scenePhase
    private let accountSession: AccountSession
    /// Real under `REAL_BACKEND`, so a consent decision actually follows the Account across
    /// devices.
    private let consentStore: VoiceEntryConsentStore
    /// StoreKit under `REAL_BACKEND` — the App Store, or `Curatr.storekit` when run from the
    /// `Curatr Real Backend` scheme — recording every purchase with the server (#92).
    private let subscriptionStore: SubscriptionStore
    private let allowanceStore: VoiceEntryAllowanceStore
    /// The List limit (#249): the server's under `REAL_BACKEND`, the same fake as the rest otherwise.
    private let listAllowanceStore: ListAllowanceStore

    init(
        accountSession: AccountSession,
        openedLink: Binding<OpenedLink?>,
        openedProfile: Binding<ProfileLink?>,
        linkToWatchAfterSignIn: Binding<SharingLink?>
    ) {
        self.accountSession = accountSession
        _openedLink = openedLink
        _openedProfile = openedProfile
        _linkToWatchAfterSignIn = linkToWatchAfterSignIn
        #if REAL_BACKEND
        _schemaRepository = State(initialValue: SupabaseSchemaRepository(accountSession: accountSession))
        _entryRepository = State(initialValue: SupabaseEntryRepository(accountSession: accountSession))
        _sharingRepository = State(initialValue: SupabaseSharingRepository(accountSession: accountSession))
        _profileRepository = State(initialValue: SupabaseProfileRepository(accountSession: accountSession))
        _moderationRepository = State(initialValue: SupabaseModerationRepository(accountSession: accountSession))
        let photoStore: PhotoStore = CachingPhotoStore(
            base: SupabasePhotoStore(accountSession: accountSession),
            reuseFor: SupabasePhotoStore.signedURLReuse
        )
        entryExtractor = SupabaseEntryExtractor(accountSession: accountSession)
        transcriber = SupabaseTranscriber(accountSession: accountSession)
        consentStore = SupabaseVoiceEntryConsentStore(accountSession: accountSession)
        subscriptionStore = StoreKitSubscriptionStore(accountSession: accountSession)
        allowanceStore = SupabaseVoiceEntryAllowanceStore(accountSession: accountSession)
        listAllowanceStore = SupabaseListAllowanceStore(accountSession: accountSession)
        fallbackTranscriber = OutboxingTranscriber(
            wrapping: AppleOnDeviceTranscriber(),
            outbox: transcriptOutbox,
            accountID: accountSession.accountID
        )
        transcriptStore = SupabaseVoiceEntryTranscriptStore(accountSession: accountSession)
        #else
        // The brand-new test Account starts with nothing, for first run (#179); everyone else gets the
        // fixtures below.
        let startsEmpty = accountSession.accountID.rawValue == SeededEntryFixtures.newAccountID
        // Seeded with two Lists, each holding Entries, so the browser, Edit List, the Entry list
        // and Add Entry all have something to open on a fresh Simulator launch — and, through the
        // second, an Entry's Place, the Place picker and a Date filter.
        let fixtureListID = ListID()
        var fixtureSchema = EditListFixtures.editingExistingSchema
        // `-fakeRequiredPhotoField YES` gives it a required Photo Field, which stops Spreadsheet
        // Import (#250), so a UI test can show that screen.
        if UserDefaults.standard.bool(forKey: "fakeRequiredPhotoField") {
            let coverID = fixtureSchema.addField(type: .photo)
            if var cover = fixtureSchema.field(coverID) {
                cover.name = "Cover"
                cover.isRequired = true
                fixtureSchema.updateField(cover)
            }
        }
        let placesListID = ListID()
        // One Main Photo among the map's Entries, so its card shows both shapes (#265).
        let kaffeinePhotoID = PhotoID()
        var placesSchema = SchemaDraft(placesEnabled: true)
        let visitedID = placesSchema.addField(type: .date)
        if var visited = placesSchema.field(visitedID) {
            visited.name = "Visited"
            placesSchema.updateField(visited)
        }
        // PROTOTYPE: a Field of every kind, all filled on Kaffeine, for the Entry content variants.
        func protoField(_ type: FieldType, _ name: String, options: [String] = []) -> FieldDraft {
            let id = placesSchema.addField(type: type)
            var field = placesSchema.field(id)!
            field.name = name
            field.options = options.map { FieldOptionDraft(name: $0, inUse: true) }
            placesSchema.updateField(field)
            return placesSchema.field(id)!
        }
        let roast = protoField(.singleSelect, "Roast", options: ["Light", "Medium", "Dark"])
        let price = protoField(.number, "Flat White £")
        let wouldReturn = protoField(.boolean, "Would Return")
        let goodFor = protoField(.multiSelect, "Good For", options: ["Laptop work", "Pastries", "Dogs welcome", "Quiet"])
        let notes = protoField(.text, "Notes")
        let menuPhotos = protoField(.photo, "Menu Photos")
        let protoValues: [FieldDraft.ID: FieldValue] = [
            visitedID: .date(Date(timeIntervalSince1970: 1_790_000_000)),
            roast.id: .singleSelect(roast.options[1].id),
            price.id: .number(3.6),
            wouldReturn.id: .boolean(true),
            goodFor.id: .multiSelect([goodFor.options[0].id, goodFor.options[1].id, goodFor.options[3].id]),
            notes.id: .text("Antipodean-style flat white, properly silky. Gets packed after 10 — grab the window bench before then. Banana bread is worth the extra quid."),
            menuPhotos.id: .photo([kaffeinePhotoID]),
        ]
        var coffeeSpotsDetails = ListDetails(name: "Coffee Spots", description: "Flat whites worth the detour.")
        // `-fakeSymbolListColors <card>/<font>` (preset names, as "teal/black") gives it a symbol icon
        // in those colours, so a UI test can show the symbol's dotted band (#275); "default/default"
        // leaves the colours untouched.
        if let colors = UserDefaults.standard.string(forKey: "fakeSymbolListColors") {
            let names = colors.split(separator: "/").map(String.init)
            coffeeSpotsDetails.icon = .symbol(name: "cup.and.saucer.fill")
            if let card = names.first.flatMap(ListColor.init(presetName:)) { coffeeSpotsDetails.cardColor = card }
            if let font = names.last.flatMap(ListColor.init(presetName:)) { coffeeSpotsDetails.fontColor = font }
        }
        // PROTOTYPE (#283): a List per card colour, each with the filled-in Entry.
        var protoSchemas: [ListID: SchemaDraft] = [:]
        var protoDetails: [ListID: ListDetails] = [:]
        var protoEntries: [ListID: [Entry]] = [:]
        let protoColors = ListColor.presets.dropFirst().map { ($0.name.capitalized, $0.color) }
            + [("Navy hex", ListColor(hex: "#1B2A49")!), ("Mint hex", ListColor(hex: "#DFF5E1")!), ("Default", .white)]
        for (name, color) in protoColors {
            let id = ListID()
            var details = ListDetails(name: name, description: "Flat whites")
            details.icon = .symbol(name: "cup.and.saucer.fill")
            details.cardColor = color
            protoSchemas[id] = placesSchema
            protoDetails[id] = details
            protoEntries[id] = [
                Entry(id: EntryID(), name: "Kaffeine \(name)", rating: 8, mainPhoto: kaffeinePhotoID,
                      place: Place(latitude: 51.5186, longitude: -0.1381, name: "Kaffeine", address: "66 Great Titchfield St, London"),
                      fieldValues: protoValues),
                Entry(id: EntryID(), name: "Monmouth Coffee", rating: 9, fieldValues: protoValues),
                Entry(id: EntryID(), name: "Unrated spot", rating: nil, fieldValues: [:]),
            ]
        }
        ProtoSet.logContrasts()
        let fakeSchemaRepository = startsEmpty ? FakeSchemaRepository() : FakeSchemaRepository(
            schemasByListID: [fixtureListID: fixtureSchema, placesListID: placesSchema].merging(protoSchemas) { $1 },
            listDetailsByListID: [
                fixtureListID: EditListFixtures.editingExistingListDetails,
                placesListID: coffeeSpotsDetails,
            ].merging(protoDetails) { $1 }
        )
        let fakeEntryRepository = startsEmpty ? FakeEntryRepository() : FakeEntryRepository(
            entriesByListID: [
                fixtureListID: EditListFixtures.existingEntries(in: fixtureSchema),
                placesListID: [
                    Entry(
                        id: EntryID(),
                        name: "Prufrock Coffee",
                        rating: 8.5,
                        place: Place(
                            latitude: 51.5203, longitude: -0.1096,
                            name: "Prufrock Coffee", address: "23-25 Leather Ln, London"
                        ),
                        fieldValues: [visitedID: .date(Date(timeIntervalSince1970: 1_790_000_000))]
                    ),
                    // A few more around London, and one without a Place, so a sort by distance (#156) and
                    // the List's map (#157) have Places to work with and an Entry without one.
                    Entry(
                        id: EntryID(),
                        name: "Monmouth Coffee",
                        rating: 9,
                        place: Place(latitude: 51.5051, longitude: -0.0912, name: "Monmouth Coffee", address: "2 Park St, London"),
                        fieldValues: [:]
                    ),
                    Entry(
                        id: EntryID(),
                        name: "Kaffeine",
                        rating: 8,
                        mainPhoto: kaffeinePhotoID,
                        place: Place(latitude: 51.5186, longitude: -0.1381, name: "Kaffeine", address: "66 Great Titchfield St, London"),
                        fieldValues: protoValues
                    ),
                    Entry(
                        id: EntryID(),
                        name: "Allpress Espresso",
                        rating: 7.5,
                        place: Place(latitude: 51.5254, longitude: -0.0773, name: "Allpress Espresso", address: "58 Redchurch St, London"),
                        fieldValues: [:]
                    ),
                    Entry(id: EntryID(), name: "The cart by the canal", rating: 6, fieldValues: [:]),
                ],
            ].merging(protoEntries) { $1 }
        )
        _schemaRepository = State(initialValue: fakeSchemaRepository)
        _entryRepository = State(initialValue: fakeEntryRepository)
        let fakePhotoStore = FakePhotoStore()
        let photoStore: PhotoStore = fakePhotoStore
        if !startsEmpty {
            Task { await fakePhotoStore.seedFixturePhoto(kaffeinePhotoID) }
        }
        // A grant-link generated here opens to the owner's own List, Photos and all, so the
        // invitee's side can be seen on one Simulator.
        _sharingRepository = State(initialValue: FakeSharingRepository(previewSource: { listID in
            guard let details = try? await fakeSchemaRepository.loadListDetails(listID: listID),
                  let schema = try? await fakeSchemaRepository.load(listID: listID),
                  let entries = try? await fakeEntryRepository.load(listID: listID)
            else { return nil }
            return SharedListPreview(listID: listID, permission: .view, details: details, schema: schema, entries: entries)
        }, photoStore: photoStore))
        _profileRepository = State(initialValue: accountSession.accountID.rawValue == SeededEntryFixtures.otherAccountID
            ? FakeProfileRepository.publicProfile()
            : FakeProfileRepository())
        _moderationRepository = State(initialValue: FakeModerationRepository())
        entryExtractor = FakeEntryExtractor()
        transcriber = FakeTranscriber()
        consentStore = FakeVoiceEntryConsentStore()
        // One fake behind all three, so buying turns the allowance monthly and lifts the List limit.
        // It starts with the Trial Grant spent, so the paywall is one tap from launch — except for
        // the brand-new Account, whose first run says what's free. A fake purchase lasts the run.
        // `-fakeListLimit <n>` lowers the List limit, so a UI test meets it without making 5 Lists.
        let fakeListLimit = UserDefaults.standard.integer(forKey: "fakeListLimit")
        // `-fakeCuratrPro YES` starts subscribed, so a UI test can reach what Curatr Pro unlocks.
        let entitlement = FakeEntitlement(
            isSubscribed: UserDefaults.standard.bool(forKey: "fakeCuratrPro"),
            trialGrantRemaining: startsEmpty ? FakeEntitlement.trialGrant : 0,
            listLimit: fakeListLimit > 0 ? fakeListLimit : FakeEntitlement.listLimit,
            ownedListCount: { (try? await fakeSchemaRepository.loadOwnedLists().count) ?? 0 }
        )
        subscriptionStore = entitlement
        allowanceStore = entitlement
        listAllowanceStore = entitlement
        fallbackTranscriber = AppleOnDeviceTranscriber()
        transcriptStore = nil
        #endif
        _photoStore = State(initialValue: photoStore)
        _photoUploads = State(initialValue: PhotoUploads(
            store: photoStore,
            stagedFiles: StagedPhotoFiles(accountID: accountSession.accountID)
        ))
    }

    var body: some View {
        HomeView(
            repository: schemaRepository,
            entryRepository: entryRepository,
            sharingRepository: sharingRepository,
            refreshID: listsRefreshID
        ) { list, opening in
            ListEntriesView(
                list: list,
                repository: schemaRepository,
                entryRepository: entryRepository,
                sharingRepository: sharingRepository,
                loadVoiceEntryAllowance: { try? await allowanceStore.allowance() },
                opening: opening
            ) { schema, writingStyle, start in
                AddEntryView(
                    listID: list.id,
                    schema: schema,
                    writingStyle: writingStyle,
                    entryRepository: entryRepository,
                    transcriber: transcriber,
                    fallbackTranscriber: fallbackTranscriber,
                    entryExtractor: entryExtractor,
                    accountSession: accountSession,
                    consentStore: consentStore,
                    allowanceStore: allowanceStore,
                    start: start
                )
            }
        }
        // The sheets sit inside the environment below, not outside it: a sheet's content gets the
        // environment where `.sheet` is attached, so attached after these it got none of them, and
        // the first Photo in a link's preview crashed reaching for `PhotoUploads`.
        .curatrSheet(item: $openedProfile) { opened in
            ProfileSheet(
                handle: opened.handle,
                sharingRepository: sharingRepository,
                isSignedIn: true,
                onWatched: { listsRefreshID += 1 }
            )
        }
        .curatrSheet(item: $openedLink) { opened in
            SharedListPreviewView(
                link: opened.link,
                repository: sharingRepository,
                isSignedIn: true,
                watchOnOpen: opened.watchOnOpen,
                onWatched: { listsRefreshID += 1 }
            )
        }
        .environment(photoUploads)
        .environment(\.photoStore, photoStore)
        .environment(\.photoImageCache, photoImageCache)
        .environment(\.profileRepository, profileRepository)
        .environment(\.moderationRepository, moderationRepository)
        .environment(\.voiceEntryConsent, VoiceEntryConsentAccess(store: consentStore, accountID: accountSession.accountID))
        .environment(\.curatrPro, CuratrProAccess(
            accountID: accountSession.accountID,
            subscriptionStore: subscriptionStore,
            voiceEntryAllowanceStore: allowanceStore,
            listAllowanceStore: listAllowanceStore
        ))
        .task {
            if let link = linkToWatchAfterSignIn {
                linkToWatchAfterSignIn = nil
                openedLink = OpenedLink(link: link, watchOnOpen: true)
            }
        }
        // Renewals, refunds and approved Ask to Buy purchases reach the server while the app is
        // open, not only when someone next opens the paywall.
        .task { await subscriptionStore.recordTransactionUpdates(for: accountSession.accountID) }
        // Photos an earlier launch staged and never saw uploaded — the app quit first (#104).
        .task { await photoUploads.resume() }
        // Drains on sign-in (the stream's first value, if online) and whenever the network comes
        // back. Coming back to the foreground drains too: the fallback runs when the cloud call
        // timed out or couldn't reach the host, which can happen with the path still "available",
        // so no path change would follow it.
        .task {
            for await _ in NetworkAvailability.becameAvailable() {
                await drainQueuedTranscripts()
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await drainQueuedTranscripts() }
            }
        }
    }

    private func drainQueuedTranscripts() async {
        guard let transcriptStore else { return }
        await transcriptOutbox.drain(for: accountSession.accountID, to: transcriptStore)
    }
}
