import Foundation

/// The signed-in Account's backend-facing dependencies, and the one place each is chosen — real
/// under `REAL_BACKEND` (see the `Curatr (Real Backend)` scheme), fake everywhere else, per #65's
/// acceptance criteria that Simulator/UI work defaults to the fake.
///
/// Built once per sign-in and kept by `AppSession`, so the app's screens and a Voice Entry from Siri
/// (#234) share one set: the fakes hold their data in memory, and an Entry saved to another set
/// would never show.
@MainActor
final class AccountServices {
    let accountSession: AccountSession
    let schemaRepository: SchemaRepository
    let entryRepository: EntryRepository
    let sharingRepository: SharingRepository
    let profileRepository: ProfileRepository
    let moderationRepository: ModerationRepository
    let photoStore: PhotoStore
    /// App-wide rather than per screen: a Photo's upload outlives the screen that started it.
    let photoUploads: PhotoUploads
    let entryExtractor: EntryExtractor
    /// Describe a List (#245): its proposer, and the transcriber for a spoken description — free,
    /// limited by the day's List Proposals, never kept, so never the Voice Entry one, nor queued by
    /// the on-device fallback's outbox.
    let listProposer: ListProposer
    let listDescriptionTranscriber: Transcriber
    let transcriber: Transcriber
    /// Always the real on-device implementation, in every build configuration — unlike
    /// `transcriber`, this doesn't depend on a backend at all, so there's no fake counterpart.
    /// Under `REAL_BACKEND` it also queues what it transcribes for `transcriptStore` (#98).
    let fallbackTranscriber: Transcriber
    /// Where queued transcripts drain to: the on-device fallback's, and Siri's. `nil` on the fakes,
    /// which keep no transcripts at all, so there nothing is queued either.
    private let transcriptStore: VoiceEntryTranscriptStore?
    private let transcriptOutbox = VoiceEntryTranscriptOutbox.shared
    /// Real under `REAL_BACKEND`, so a consent decision actually follows the Account across
    /// devices.
    let consentStore: VoiceEntryConsentStore
    /// StoreKit under `REAL_BACKEND` — the App Store, or `Curatr.storekit` when run from the
    /// `Curatr Real Backend` scheme — recording every purchase with the server (#92).
    let subscriptionStore: SubscriptionStore
    let allowanceStore: VoiceEntryAllowanceStore
    /// The List limit (#249): the server's under `REAL_BACKEND`, the same fake as the rest otherwise.
    let listAllowanceStore: ListAllowanceStore

    init(accountSession: AccountSession) {
        self.accountSession = accountSession
        #if REAL_BACKEND
        schemaRepository = SupabaseSchemaRepository(accountSession: accountSession)
        entryRepository = SupabaseEntryRepository(accountSession: accountSession)
        sharingRepository = SupabaseSharingRepository(accountSession: accountSession)
        profileRepository = SupabaseProfileRepository(accountSession: accountSession)
        moderationRepository = SupabaseModerationRepository(accountSession: accountSession)
        let photoStore: PhotoStore = CachingPhotoStore(
            base: SupabasePhotoStore(accountSession: accountSession),
            reuseFor: SupabasePhotoStore.signedURLReuse
        )
        entryExtractor = SupabaseEntryExtractor(accountSession: accountSession)
        listProposer = SupabaseListProposer(accountSession: accountSession)
        listDescriptionTranscriber = SupabaseTranscriber(accountSession: accountSession, purpose: .listProposal)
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
        // Fresh Lists each launch take a fresh sort and filter with them; Recent Entries' are kept under
        // one key whatever the Lists, so they're cleared here to start alike, and a UI test's left
        // over never narrows the next one's (#300).
        EntryQueryStore().saveRecent(RecentEntryQuery())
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
        // `-fakeCoffeeSpotsFields <every|none>`: "every" gives it a Field of every type, all filled on
        // Kaffeine and none on Monmouth Coffee, so a UI test can show the Entry screen's spec sheet
        // (#282); "none" gives it no Fields at all. Left out, it has its one Date Field.
        let coffeeSpotsFields = UserDefaults.standard.string(forKey: "fakeCoffeeSpotsFields")
        func addPlacesField(_ type: FieldType, _ name: String, options: [FieldOptionDraft] = []) -> FieldDraft.ID {
            let id = placesSchema.addField(type: type)
            if var field = placesSchema.field(id) {
                field.name = name
                field.options = options
                placesSchema.updateField(field)
            }
            return id
        }
        var prufrockValues: [FieldDraft.ID: FieldValue] = [:]
        var kaffeineValues: [FieldDraft.ID: FieldValue] = [:]
        let visited = FieldValue.date(Date(timeIntervalSince1970: 1_790_000_000))
        if coffeeSpotsFields != "none" {
            let visitedID = addPlacesField(.date, "Visited")
            prufrockValues[visitedID] = visited
            if coffeeSpotsFields == "every" { kaffeineValues[visitedID] = visited }
        }
        let menuPhotoIDs = [PhotoID(), PhotoID()]
        if coffeeSpotsFields == "every" {
            let roasts = ["Light", "Medium", "Dark"].map { FieldOptionDraft(name: $0) }
            kaffeineValues[addPlacesField(.singleSelect, "Roast", options: roasts)] = .singleSelect(roasts[1].id)
            kaffeineValues[addPlacesField(.number, "Flat White £")] = .number(3.6)
            kaffeineValues[addPlacesField(.boolean, "Would Return")] = .boolean(true)
            kaffeineValues[addPlacesField(.boolean, "Takes Bookings")] = .boolean(false)
            let uses = [
                FieldOptionDraft(name: "Laptop work"),
                FieldOptionDraft(name: "Pastries"),
                FieldOptionDraft(name: "Quiet", retired: true),
            ]
            kaffeineValues[addPlacesField(.multiSelect, "Good For", options: uses)] = .multiSelect(uses.map(\.id))
            kaffeineValues[addPlacesField(.text, "Notes")] = .text(
                "Antipodean-style flat white, properly silky. Gets packed after 10, so grab the window bench before then. Banana bread is worth the extra quid."
            )
            kaffeineValues[addPlacesField(.photo, "Menu Photos")] = .photo(menuPhotoIDs)
            _ = addPlacesField(.text, "Wi-Fi Password")
        }
        var coffeeSpotsDetails = ListDetails(name: "Coffee Spots", description: "Flat whites worth the detour.")
        // `-fakeSymbolListColor <colour>` (as a List stores it: "#5FD9D0", or an old preset's name) gives
        // it a symbol icon on that card, so a UI test can show a List's palette (#283) and its
        // symbol's dotted band (#275); "default" leaves the colour untouched.
        if let color = UserDefaults.standard.string(forKey: "fakeSymbolListColor") {
            coffeeSpotsDetails.icon = .symbol(name: "cup.and.saucer.fill")
            if let card = ListColor(stored: color) { coffeeSpotsDetails.cardColor = card }
        }
        // `-fakeSecondListColor <colour>` gives it that second colour (#286).
        if let second = UserDefaults.standard.string(forKey: "fakeSecondListColor") {
            coffeeSpotsDetails.secondColor = ListColor(stored: second)
        }
        let fakeSchemaRepository = startsEmpty ? FakeSchemaRepository() : FakeSchemaRepository(
            schemasByListID: [fixtureListID: fixtureSchema, placesListID: placesSchema],
            listDetailsByListID: [
                fixtureListID: EditListFixtures.editingExistingListDetails,
                placesListID: coffeeSpotsDetails,
            ]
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
                        fieldValues: prufrockValues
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
                        fieldValues: kaffeineValues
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
            ]
        )
        schemaRepository = fakeSchemaRepository
        entryRepository = fakeEntryRepository
        let fakePhotoStore = FakePhotoStore()
        let photoStore: PhotoStore = fakePhotoStore
        if !startsEmpty {
            Task {
                for photoID in [kaffeinePhotoID] + menuPhotoIDs { await fakePhotoStore.seedFixturePhoto(photoID) }
            }
        }
        // A grant-link generated here opens to the owner's own List, Photos and all, so the
        // invitee's side can be seen on one Simulator.
        sharingRepository = FakeSharingRepository(previewSource: { listID in
            guard let details = try? await fakeSchemaRepository.loadListDetails(listID: listID),
                  let schema = try? await fakeSchemaRepository.load(listID: listID),
                  let entries = try? await fakeEntryRepository.load(listID: listID)
            else { return nil }
            return SharedListPreview(listID: listID, permission: .view, details: details, schema: schema, entries: entries)
        }, photoStore: photoStore)
        profileRepository = accountSession.accountID.rawValue == SeededEntryFixtures.otherAccountID
            ? FakeProfileRepository.publicProfile()
            : FakeProfileRepository()
        moderationRepository = FakeModerationRepository()
        // `-fakeVoiceEntries YES` lets Voice Entry run on the fakes, from Siri too (#234): consent
        // given, Voice Entries left, and whatever is said filling the Entry in. Written with
        // `defaults write` instead, it holds when Siri launches the app itself.
        let fakesVoiceEntries = UserDefaults.standard.bool(forKey: "fakeVoiceEntries")
        entryExtractor = fakesVoiceEntries ? FakeEntryExtractor(answer: FakeEntryExtractor.fillingRequiredOnFollowUp) : FakeEntryExtractor()
        listProposer = FakeListProposer()
        // Every recording "hears" the same idea, so speaking runs end to end on the Simulator.
        listDescriptionTranscriber = FakeTranscriber(results: Array(
            repeating: .success("Ramen shops I've tried, with the broth and how long the queue was"),
            count: 100
        ))
        transcriber = FakeTranscriber()
        consentStore = FakeVoiceEntryConsentStore(
            statusesByAccountID: fakesVoiceEntries ? [accountSession.accountID: .accepted] : [:]
        )
        // One fake behind all three, so buying turns the allowance monthly and lifts the List limit.
        // It starts with the Trial Grant spent, so the paywall is one tap from launch — except for
        // the brand-new Account, whose first run says what's free. A fake purchase lasts the run.
        // `-fakeListLimit <n>` lowers the List limit, so a UI test meets it without making 5 Lists.
        let fakeListLimit = UserDefaults.standard.integer(forKey: "fakeListLimit")
        // `-fakeCuratrPro YES` starts subscribed, so a UI test can reach what Curatr Pro unlocks.
        let entitlement = FakeEntitlement(
            isSubscribed: UserDefaults.standard.bool(forKey: "fakeCuratrPro"),
            trialGrantRemaining: startsEmpty || fakesVoiceEntries ? FakeEntitlement.trialGrant : 0,
            listLimit: fakeListLimit > 0 ? fakeListLimit : FakeEntitlement.listLimit,
            ownedListCount: { (try? await fakeSchemaRepository.loadOwnedLists().count) ?? 0 }
        )
        subscriptionStore = entitlement
        allowanceStore = entitlement
        listAllowanceStore = entitlement
        fallbackTranscriber = AppleOnDeviceTranscriber()
        transcriptStore = nil
        #endif
        self.photoStore = photoStore
        photoUploads = PhotoUploads(
            store: photoStore,
            stagedFiles: StagedPhotoFiles(accountID: accountSession.accountID)
        )
    }

    func drainQueuedTranscripts() async {
        guard let transcriptStore else { return }
        await transcriptOutbox.drain(for: accountSession.accountID, to: transcriptStore)
    }

    /// What Siri needs of these (#234). Siri makes its own transcript, so nothing has kept it yet:
    /// it's queued as the on-device fallback's is, and sent without holding the Voice Entry up.
    var siri: SiriBackend {
        SiriBackend(
            accountID: accountSession.accountID,
            schemaRepository: schemaRepository,
            sharingRepository: sharingRepository,
            entryRepository: entryRepository,
            extractor: entryExtractor,
            consentStore: consentStore,
            allowanceStore: allowanceStore,
            keepTranscript: { [self] transcript in
                guard transcriptStore != nil else { return }
                try? await transcriptOutbox.enqueue(transcript, for: accountSession.accountID)
                Task { await drainQueuedTranscripts() }
            }
        )
    }
}
