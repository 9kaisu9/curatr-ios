import SwiftUI

@main
struct CuratrApp: App {
    @State private var authSessionStore = AuthSessionStore(client: SupabaseConfig.client)

    var body: some Scene {
        WindowGroup {
            Group {
                if let accountSession = authSessionStore.accountSession {
                    SignedInRootView(accountSession: accountSession)
                } else {
                    SignInView(store: authSessionStore)
                }
            }
            // `CuratrColor` is a single fixed palette — a cream ground, white fields, black
            // borders — with no dark counterpart designed for it. Left adaptive, only the colors
            // SwiftUI supplies by default would flip, so on a device in Dark Mode black text
            // became white text on a still-white field and vanished. Pinning the scheme keeps
            // what's drawn and what's inherited in agreement until a dark palette actually exists.
            .preferredColorScheme(.light)
        }
    }
}

/// The signed-in app: the List browser, and the one place each backend-facing dependency is
/// chosen — real under `REAL_BACKEND` (see the `Curatr (Real Backend)` scheme), fake everywhere
/// else, per #65's acceptance criteria that Simulator/UI work defaults to the fake.
private struct SignedInRootView: View {
    /// Held in `@State`, like the rest, so a re-render can't swap in a fresh fake and lose the
    /// Lists created against the old one.
    @State private var schemaRepository: SchemaRepository
    @State private var entryRepository: EntryRepository
    private let entryExtractor: EntryExtractor
    private let transcriber: Transcriber
    /// Always the real on-device implementation, in every build configuration — unlike
    /// `transcriber`, this doesn't depend on a backend at all, so there's no fake counterpart.
    private let fallbackTranscriber: Transcriber = AppleOnDeviceTranscriber()
    private let accountSession: AccountSession
    /// Real under `REAL_BACKEND`, so a consent decision actually follows the Account across
    /// devices.
    private let consentStore: VoiceEntryConsentStore

    init(accountSession: AccountSession) {
        self.accountSession = accountSession
        #if REAL_BACKEND
        _schemaRepository = State(initialValue: SupabaseSchemaRepository(accountSession: accountSession))
        _entryRepository = State(initialValue: SupabaseEntryRepository(accountSession: accountSession))
        entryExtractor = SupabaseEntryExtractor(accountSession: accountSession)
        transcriber = SupabaseTranscriber(accountSession: accountSession)
        consentStore = SupabaseVoiceEntryConsentStore(accountSession: accountSession)
        #else
        // Seeded with one List so the browser, Edit List and Add Entry all have something to open
        // on a fresh Simulator launch.
        let fixtureListID = ListID()
        _schemaRepository = State(initialValue: FakeSchemaRepository(
            schemasByListID: [fixtureListID: EditListFixtures.editingExistingSchema],
            listDetailsByListID: [fixtureListID: EditListFixtures.editingExistingListDetails]
        ))
        _entryRepository = State(initialValue: FakeEntryRepository())
        entryExtractor = FakeEntryExtractor()
        transcriber = FakeTranscriber()
        consentStore = FakeVoiceEntryConsentStore()
        #endif
    }

    var body: some View {
        ListBrowserView(repository: schemaRepository) { list in
            ListEntriesView(list: list, repository: schemaRepository) { schema in
                AddEntryView(
                    listID: list.id,
                    schema: schema,
                    entryRepository: entryRepository,
                    transcriber: transcriber,
                    fallbackTranscriber: fallbackTranscriber,
                    entryExtractor: entryExtractor,
                    accountSession: accountSession,
                    consentStore: consentStore
                )
            }
        }
    }
}
