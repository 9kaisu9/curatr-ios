import SwiftUI

@main
struct CuratrApp: App {
    @State private var authSessionStore = AuthSessionStore(client: SupabaseConfig.client)

    var body: some Scene {
        WindowGroup {
            Group {
                if let accountSession = authSessionStore.accountSession {
                    RootPlaceholderView(accountSession: accountSession)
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

/// Placeholder entry point until a real List browser exists. Its one job today is giving the
/// create-List and edit-List flows somewhere to be presented from, as the bottom-sheet modals
/// they're designed to be.
private struct RootPlaceholderView: View {
    @State private var isCreatingList = false
    @State private var isEditingList = false
    @State private var isAddingEntry = false
    @State private var editingRepository = FakeSchemaRepository(
        schemasByListID: [Self.editingListID: EditListFixtures.editingExistingSchema],
        listDetailsByListID: [Self.editingListID: EditListFixtures.editingExistingListDetails]
    )
    /// Real against Postgres in the `REAL_BACKEND` build configuration (see the `Curatr (Real
    /// Backend)` scheme); fake everywhere else, per #65's acceptance criteria — Simulator/UI work
    /// defaults to the fake.
    @State private var entryRepository: EntryRepository
    /// Matches `entryRepository`: the seeded test List's fixed ids under `REAL_BACKEND` (a real
    /// save needs Field ids that exist in Postgres), `AddEntryFixtures`'s ones otherwise.
    private let addEntryListID: ListID
    private let addEntrySchema: SchemaDraft
    /// Real against the deployed extraction Edge Function under `REAL_BACKEND`, matching
    /// `entryRepository`'s own split; fake everywhere else.
    private let entryExtractor: EntryExtractor
    /// Real against the deployed `transcribe-audio` Edge Function under `REAL_BACKEND`, matching
    /// `entryExtractor`'s own split; fake everywhere else.
    private let transcriber: Transcriber
    /// Always the real on-device implementation, in every build configuration — unlike
    /// `transcriber`, this doesn't depend on a backend at all, so there's no fake counterpart.
    private let fallbackTranscriber: Transcriber = AppleOnDeviceTranscriber()
    private let accountSession: AccountSession
    /// Real against Postgres under `REAL_BACKEND`, so a consent decision actually follows the
    /// Account across devices; fake everywhere else, matching `entryRepository`'s own split.
    private let consentStore: VoiceEntryConsentStore

    private static let editingListID = ListID()

    init(accountSession: AccountSession) {
        self.accountSession = accountSession
        #if REAL_BACKEND
        _entryRepository = State(initialValue: SupabaseEntryRepository(accountSession: accountSession))
        entryExtractor = SupabaseEntryExtractor(accountSession: accountSession)
        transcriber = SupabaseTranscriber(accountSession: accountSession)
        consentStore = SupabaseVoiceEntryConsentStore(accountSession: accountSession)
        addEntryListID = SeededEntryFixtures.listID
        addEntrySchema = SeededEntryFixtures.schema
        #else
        _entryRepository = State(initialValue: FakeEntryRepository())
        entryExtractor = FakeEntryExtractor()
        transcriber = FakeTranscriber()
        consentStore = FakeVoiceEntryConsentStore()
        addEntryListID = AddEntryFixtures.listID
        addEntrySchema = AddEntryFixtures.schema
        #endif
    }

    var body: some View {
        VStack(spacing: CuratrSpacing.medium) {
            CuratrPillButton(title: "New List", action: { isCreatingList = true })
            CuratrPillButton(title: "Edit Existing List", filled: false, action: { isEditingList = true })
            CuratrPillButton(title: "Add Entry", filled: false, action: { isAddingEntry = true })
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(CuratrColor.background)
        .sheet(isPresented: $isCreatingList) {
            CreateListFlowView(repository: FakeSchemaRepository())
        }
        .sheet(isPresented: $isEditingList) {
            EditListFlowView(listID: Self.editingListID, repository: editingRepository)
        }
        .sheet(isPresented: $isAddingEntry) {
            AddEntryView(
                listID: addEntryListID,
                schema: addEntrySchema,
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
