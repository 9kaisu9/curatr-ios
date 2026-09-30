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
    /// Real against Postgres under `REAL_BACKEND`, so a created or edited List actually persists;
    /// fake everywhere else, seeded with `EditListFixtures` so the edit flow has something to open.
    private let schemaRepository: SchemaRepository
    /// Which List "Edit Existing List" opens: the seeded one under `REAL_BACKEND` (an edit needs a
    /// List that exists in Postgres), the fake repository's own fixture List otherwise.
    private let editingListID: ListID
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

    /// The fake repository's fixture List id. Fixed rather than minted per launch so the
    /// repository seeded with it below and the sheet that opens it can't drift apart.
    private static let fakeEditingListID = ListID()

    init(accountSession: AccountSession) {
        self.accountSession = accountSession
        #if REAL_BACKEND
        schemaRepository = SupabaseSchemaRepository(accountSession: accountSession)
        editingListID = SeededEntryFixtures.listID
        _entryRepository = State(initialValue: SupabaseEntryRepository(accountSession: accountSession))
        entryExtractor = SupabaseEntryExtractor(accountSession: accountSession)
        transcriber = SupabaseTranscriber(accountSession: accountSession)
        consentStore = SupabaseVoiceEntryConsentStore(accountSession: accountSession)
        addEntryListID = SeededEntryFixtures.listID
        addEntrySchema = SeededEntryFixtures.schema
        #else
        schemaRepository = FakeSchemaRepository(
            schemasByListID: [Self.fakeEditingListID: EditListFixtures.editingExistingSchema],
            listDetailsByListID: [Self.fakeEditingListID: EditListFixtures.editingExistingListDetails]
        )
        editingListID = Self.fakeEditingListID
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
            #if DEBUG
            BackendBadgeView()
                .padding(.bottom, CuratrSpacing.large)
            #endif
            CuratrPillButton(title: "New List", action: { isCreatingList = true })
            CuratrPillButton(title: "Edit Existing List", filled: false, action: { isEditingList = true })
            CuratrPillButton(title: "Add Entry", filled: false, action: { isAddingEntry = true })
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(CuratrColor.background)
        .sheet(isPresented: $isCreatingList) {
            CreateListFlowView(repository: schemaRepository)
        }
        .sheet(isPresented: $isEditingList) {
            EditListFlowView(listID: editingListID, repository: schemaRepository)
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
