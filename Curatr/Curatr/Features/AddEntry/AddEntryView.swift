import SwiftUI

/// How Add Entry opens: on the form, or straight down the mic's path to Voice Entry — an empty
/// List's "Speak an Entry" (#179) — or on the form filled in with what Siri heard, to finish (#234).
enum AddEntryStart: Hashable, Identifiable {
    case typing
    case speaking
    case finishing(EntryDraft)

    var id: Self { self }
}

/// The Add Entry screen: one flat form, never a multi-step pager, reachable by typing directly or
/// by recording and landing here pre-filled with what extraction proposed — the same screen either
/// way. Always starts with the fixed header every Entry carries (Name, Main Photo, and Rating and
/// Place if the List's Schema has them on), followed by the List's own Fields in Schema order.
/// Saving is blocked only by `EntryDraft.validate(against:)`'s two rules; nothing about how a value
/// arrived matters.
///
/// Opened from an empty List's "Speak an Entry" (#179), it goes straight down the mic's own path
/// on appearing — consent if never given, then the allowance check, then Voice Entry, waiting on
/// its record button — so every branch (declined, paywall, month spent) is the one a mic tap
/// would take.
struct AddEntryView: View {
    let listID: ListID
    let schema: SchemaDraft
    let writingStyle: WritingStyle
    let entryRepository: EntryRepository
    let transcriber: Transcriber
    let fallbackTranscriber: Transcriber
    let entryExtractor: EntryExtractor
    let accountSession: AccountSession
    let consentStore: VoiceEntryConsentStore
    let allowanceStore: VoiceEntryAllowanceStore
    /// `.speaking` starts down the mic's path as soon as this appears, as if the mic were tapped.
    var start: AddEntryStart = .typing
    var onSaved: () -> Void = {}

    @Environment(\.dismiss) private var dismiss
    @Environment(PhotoUploads.self) private var photoUploads
    @Environment(\.scenePhase) private var scenePhase

    @State private var entry: EntryDraft
    @State private var isSaving = false
    @State private var didSave = false
    @State private var saveErrorMessage: String?
    @State private var isPresentingVoiceEntry = false
    /// `false` until `loadVoiceEntryConsent()` resolves, and for good if it fails outright — the mic
    /// stays hidden (fail closed) rather than risk recording on an unknown consent status.
    @State private var hasLoadedVoiceEntryConsent = false
    /// `nil` once loaded means the Account has never decided.
    @State private var voiceEntryConsent: VoiceEntryConsentStatus?
    @State private var isPresentingConsent = false
    @State private var consentErrorMessage: String?
    /// The server's count, re-read on open and after every Voice Entry and purchase. `nil` until
    /// it loads, or if it can't: then recording is offered anyway, since the server refuses a
    /// Voice Entry with nothing left whatever this says.
    @State private var voiceEntryAllowance: VoiceEntryAllowance?
    @State private var isPresentingPaywall = false
    @State private var resetNotice: String?

    init(
        listID: ListID,
        schema: SchemaDraft,
        writingStyle: WritingStyle,
        entryRepository: EntryRepository,
        transcriber: Transcriber,
        fallbackTranscriber: Transcriber,
        entryExtractor: EntryExtractor,
        accountSession: AccountSession,
        consentStore: VoiceEntryConsentStore,
        allowanceStore: VoiceEntryAllowanceStore,
        start: AddEntryStart = .typing,
        onSaved: @escaping () -> Void = {}
    ) {
        self.listID = listID
        self.schema = schema
        self.writingStyle = writingStyle
        self.entryRepository = entryRepository
        self.transcriber = transcriber
        self.fallbackTranscriber = fallbackTranscriber
        self.entryExtractor = entryExtractor
        self.accountSession = accountSession
        self.consentStore = consentStore
        self.allowanceStore = allowanceStore
        self.start = start
        self.onSaved = onSaved
        if case let .finishing(entry) = start {
            self._entry = State(initialValue: entry)
        } else {
            self._entry = State(initialValue: EntryDraft(schema: schema))
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            CuratrModalHeader(title: "Add Entry", onClose: { dismiss() })
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: CuratrSpacing.large) {
                        nameAndMainPhotoRow
                        RatingAndPlaceRow(
                            schema: schema,
                            rating: ratingBinding,
                            place: Binding(get: { entry.place }, set: { entry.setPlace($0) }),
                            isRatingVoiceFilled: entry.ratingWasProposedByVoice,
                            isPlaceVoiceFilled: entry.placeWasProposedByVoice
                        )
                        if arrivedAsFavorite {
                            favoriteRow
                        }
                        ForEach(schema.fields) { field in
                            FieldValueRowView(
                                field: field,
                                value: fieldValueBinding(for: field),
                                isVoiceFilled: entry.fieldValue(for: field.id)?.wasProposedByVoice ?? false
                            )
                        }
                    }
                    .padding(.horizontal, CuratrSpacing.screenHorizontal)
                    .padding(.top, CuratrSpacing.section)
                    .padding(.bottom, CuratrSpacing.section)
                }
                .curatrScrollEdgeLine(atBottom: true)
                .background(CuratrColor.background)
                CreateListPageActions(
                    primaryTitle: isSaving ? "Saving…" : "Save",
                    primaryAction: save,
                    primaryDisabled: !canSave
                ) {
                    if hasLoadedVoiceEntryConsent {
                        micButton
                    }
                }
                // A bar of its own below the form, which ends at its top.
                .background(CuratrColor.background)
            }
        }
        .background(CuratrColor.background)
        .task {
            // A sheet presented over this one while it is still sliding up is dropped without a
            // word — and its flag stays set, so nothing shows and the mic can't bring it back. On a
            // fast connection both loads can land inside that window, so "Speak an Entry" waits
            // for this sheet to have arrived as well, timed alongside the loads rather than after.
            async let arrived: Void = Self.waitForPresentation(start)
            await loadVoiceEntryConsent()
            // Consent unknown means the mic stays hidden, so "Speak an Entry" lands on the form.
            if start == .speaking, hasLoadedVoiceEntryConsent {
                await loadVoiceEntryAllowance()
                await arrived
                askForVoiceEntry()
            }
        }
        .task { await loadVoiceEntryAllowance() }
        // The server's count can move while the app is away — a renewal, the month turning over,
        // a Voice Entry on another device — so it's re-read on coming back (#7).
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await loadVoiceEntryAllowance() }
            }
        }
        // Closed without saving: the Photos taken for this Entry have nowhere to go.
        .onDisappear {
            if !didSave {
                photoUploads.discard(entry.photoIDs)
            }
        }
        .curatrSheet(isPresented: $isPresentingVoiceEntry, onDismiss: { Task { await loadVoiceEntryAllowance() } }) {
            VoiceEntryView(
                schema: schema,
                writingStyle: writingStyle,
                entry: entry,
                allowance: voiceEntryAllowance,
                transcriber: transcriber,
                fallbackTranscriber: fallbackTranscriber,
                extractor: entryExtractor,
                loadAllowance: { try? await allowanceStore.allowance() },
                onContinue: { entry = $0 }
            )
        }
        .curatrSheet(isPresented: $isPresentingPaywall) {
            PaywallView(reason: .voiceEntriesUsed) {
                isPresentingPaywall = false
                Task { await loadVoiceEntryAllowance() }
            }
        }
        .curatrErrorDialog("No Voice Entries left this month", message: $resetNotice)
        // Voice Entry opens only once the consent sheet has gone — presenting a second sheet while
        // the first is still dismissing would be dropped.
        .curatrSheet(isPresented: $isPresentingConsent, onDismiss: {
            if voiceEntryConsent == .accepted {
                startVoiceEntry()
            }
        }) {
            VoiceEntryConsentView(onDecision: handleConsentDecision)
                // On the consent sheet, which is still up when its decision fails to save: a
                // dialog can only present from whatever is on top.
                .curatrErrorDialog("Couldn't save your choice", message: $consentErrorMessage)
        }
        .curatrErrorDialog("Couldn't save", message: $saveErrorMessage)
    }

    /// Long enough for a sheet's slide-up to finish, and only waited out when about to present
    /// another sheet straight away.
    private static func waitForPresentation(_ start: AddEntryStart) async {
        guard start == .speaking else { return }
        try? await Task.sleep(for: .milliseconds(600))
    }

    // MARK: Voice Entry consent

    /// Only loads the decision: `VoiceEntryConsentView` waits for a tap on the mic, so it answers
    /// something the user just asked for rather than interrupting everyone who only types.
    private func loadVoiceEntryConsent() async {
        do {
            voiceEntryConsent = try await consentStore.status(for: accountSession.accountID)
            hasLoadedVoiceEntryConsent = true
        } catch {
            // Fail closed: the mic stays hidden this visit rather than risk recording (or
            // re-prompting) on an unknown consent status.
        }
    }

    private func handleConsentDecision(_ accepted: Bool) {
        let status: VoiceEntryConsentStatus = accepted ? .accepted : .declined
        Task {
            do {
                try await consentStore.recordDecision(status, for: accountSession.accountID)
                voiceEntryConsent = status
                isPresentingConsent = false
            } catch {
                consentErrorMessage = error.localizedDescription
            }
        }
    }

    // MARK: Voice Entry allowance

    private func loadVoiceEntryAllowance() async {
        voiceEntryAllowance = try? await allowanceStore.allowance()
    }

    /// Until the Account has said yes to Voice Entry — never asked, or "Not now" last time — this
    /// asks first; a yes goes straight on to Voice Entry.
    private func askForVoiceEntry() {
        if voiceEntryConsent == .accepted {
            startVoiceEntry()
        } else {
            isPresentingConsent = true
        }
    }

    /// Checks before recording, never after (#7): someone out of Voice Entries is told so before
    /// they've said anything, rather than having their words taken and then refused.
    private func startVoiceEntry() {
        switch voiceEntryAllowance?.gate ?? .record {
        case .record:
            isPresentingVoiceEntry = true
        case .paywall:
            isPresentingPaywall = true
        case .waitForReset(let resetsAt):
            let moreArrive = resetsAt.map { " More arrive on \(VoiceEntryAllowance.resetDay($0, locale: .current))." } ?? ""
            resetNotice = "You've used all of this month's Voice Entries.\(moreArrive) You can still type this Entry."
        }
    }

    // MARK: Fixed header

    /// The bottom bar's mic, beside Save.
    private var micButton: some View {
        Button { askForVoiceEntry() } label: {
            Image(systemName: "mic.fill")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(CuratrColor.onButton)
                .frame(width: 44, height: 44)
                .curatrShape(.iconButton, fill: CuratrColor.button, border: CuratrColor.buttonBorder, elevation: .pressable)
        }
        .buttonStyle(.curatr)
        .accessibilityLabel("Record a Voice Entry")
    }

    /// Name and Main Photo side by side, mirroring `NameDetailsPageView`'s own Name-plus-Image row.
    private var nameAndMainPhotoRow: some View {
        HStack(alignment: .top, spacing: CuratrSpacing.medium) {
            VStack(alignment: .leading, spacing: CuratrSpacing.small) {
                FieldLabel(text: "Name", isRequired: true, isVoiceFilled: entry.nameWasProposedByVoice)
                CuratrTextField(placeholder: "e.g. Padella", text: nameBinding, wraps: true)
            }
            VStack(alignment: .leading, spacing: CuratrSpacing.small) {
                FieldLabel(text: "Main Photo")
                MainPhotoControl(mainPhoto: mainPhotoBinding)
            }
        }
    }

    private var nameBinding: Binding<String> {
        Binding(get: { entry.name }, set: { entry.setName($0) })
    }

    private var mainPhotoBinding: Binding<PhotoID?> {
        Binding(get: { entry.mainPhoto }, set: { entry.setMainPhoto($0) })
    }

    private var ratingBinding: Binding<Double?> {
        Binding(get: { entry.rating }, set: { entry.setRating($0) })
    }

    /// Whether what Siri heard made this a Favorite (#234): the one way Add Entry holds the mark, so
    /// the one time it shows it, to be seen and cleared before saving.
    private var arrivedAsFavorite: Bool {
        if case let .finishing(entry) = start { entry.isFavorite } else { false }
    }

    private var favoriteRow: some View {
        HStack {
            FieldLabel(text: "Favorite", isVoiceFilled: entry.favoriteWasProposedByVoice)
            Spacer()
            FavoriteToggle(isFavorite: Binding(get: { entry.isFavorite }, set: { entry.setFavorite($0) }))
        }
    }

    // MARK: Fields

    private func fieldValueBinding(for field: FieldDraft) -> Binding<FieldValue?> {
        Binding(
            get: { entry.fieldValue(for: field.id)?.value },
            set: { entry.setFieldValue($0, for: field.id) }
        )
    }

    // MARK: Save

    /// Save is blocked only by `EntryDraft.validate(against:)`'s two rules — a required field's
    /// red star (`FieldLabel`) tells you why up front, so no separate "is required" copy is needed
    /// once Save itself is disabled.
    private var canSave: Bool {
        entry.validate(against: schema).isEmpty
    }

    private func save() {
        guard canSave else { return }
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                _ = try await entryRepository.save(entry: entry, to: listID)
                didSave = true
                // Only now can the Photos upload: their rows came with the Entry. Not awaited —
                // the Entry is saved whatever happens to them, and one that fails shows Retry
                // wherever the Entry is opened next.
                let photoIDs = entry.photoIDs
                Task { await photoUploads.upload(photoIDs) }
                onSaved()
                dismiss()
            } catch {
                saveErrorMessage = error.localizedDescription
            }
        }
    }
}
