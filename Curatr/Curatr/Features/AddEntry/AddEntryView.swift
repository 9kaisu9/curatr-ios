import SwiftUI

/// The Add Entry screen: one flat form, never a multi-step pager, reachable by typing directly or
/// by recording and landing here pre-filled with what extraction proposed — the same screen either
/// way. Always starts with the fixed header every Entry carries (Name, Main Photo, Rating if the
/// List's Schema has it on), followed by the List's own Fields in Schema order. Saving is blocked
/// only by `EntryDraft.validate(against:)`'s two rules; nothing about how a value arrived matters.
struct AddEntryView: View {
    let listID: ListID
    let schema: SchemaDraft
    let entryRepository: EntryRepository
    let transcriber: Transcriber
    let fallbackTranscriber: Transcriber
    let entryExtractor: EntryExtractor
    let accountSession: AccountSession
    let consentStore: VoiceEntryConsentStore
    var onSaved: () -> Void = {}

    @Environment(\.dismiss) private var dismiss
    @Environment(PhotoUploads.self) private var photoUploads

    @State private var entry: EntryDraft
    @State private var isSaving = false
    @State private var didSave = false
    @State private var saveErrorMessage: String?
    @State private var recorder = VoiceEntryRecorder()
    @State private var isRecording = false
    @State private var isShowingTranscript = false
    /// The transcript behind `entry`'s current voice-proposed values — `nil` until a Voice Entry
    /// has completed once. Kept around (not shown inline) so `VoiceEntryTranscriptView` has
    /// something to show on demand instead of cluttering the form with it directly.
    @State private var voiceTranscript: String?
    /// `nil` until `loadVoiceEntryConsent()` resolves, or if it fails outright — either way the
    /// record control stays hidden (fail closed) rather than risk offering it un-consented.
    @State private var voiceEntryConsent: VoiceEntryConsentStatus?
    @State private var isPresentingConsent = false
    @State private var consentErrorMessage: String?

    init(
        listID: ListID,
        schema: SchemaDraft,
        entryRepository: EntryRepository,
        transcriber: Transcriber,
        fallbackTranscriber: Transcriber,
        entryExtractor: EntryExtractor,
        accountSession: AccountSession,
        consentStore: VoiceEntryConsentStore,
        onSaved: @escaping () -> Void = {}
    ) {
        self.listID = listID
        self.schema = schema
        self.entryRepository = entryRepository
        self.transcriber = transcriber
        self.fallbackTranscriber = fallbackTranscriber
        self.entryExtractor = entryExtractor
        self.accountSession = accountSession
        self.consentStore = consentStore
        self.onSaved = onSaved
        self._entry = State(initialValue: EntryDraft(schema: schema))
    }

    var body: some View {
        VStack(spacing: 0) {
            CuratrModalHeader(title: "Add Entry", onClose: { dismiss() }, closeButtonBackground: CuratrColor.primary)
            ZStack(alignment: .bottom) {
                ScrollView {
                    VStack(alignment: .leading, spacing: CuratrSpacing.large) {
                        if voiceEntryConsent == .accepted {
                            recordRow
                        }
                        nameAndMainPhotoRow
                        if schema.ratingEnabled {
                            ratingField
                        }
                        ForEach(schema.fields) { field in
                            FieldValueRowView(field: field, value: fieldValueBinding(for: field))
                        }
                    }
                    .padding(.horizontal, CuratrSpacing.screenHorizontal)
                    .padding(.top, CuratrSpacing.section)
                    .padding(.bottom, CuratrSpacing.floatingControlsClearance)
                }
                .background(CuratrColor.background)
                CreateListPageActions(
                    onBack: nil,
                    primaryTitle: isSaving ? "Saving…" : "Save",
                    primaryAction: save,
                    primaryDisabled: !canSave
                )
            }
        }
        .background(CuratrColor.background)
        .overlay(TopRoundedBorder(radius: CuratrRadius.large).stroke(CuratrColor.border, lineWidth: 1))
        .presentationCornerRadius(CuratrRadius.large)
        .task { await loadVoiceEntryConsent() }
        // Closed without saving: the Photos taken for this Entry have nowhere to go.
        .onDisappear {
            if !didSave {
                photoUploads.discard(entry.photoIDs)
            }
        }
        .sheet(isPresented: $isRecording) {
            VoiceEntryRecordingView(
                recorder: recorder,
                schema: schema,
                transcriber: transcriber,
                fallbackTranscriber: fallbackTranscriber,
                extractor: entryExtractor,
                onProposed: { proposed, transcript in
                    entry = proposed.keepingPhotos(from: entry)
                    voiceTranscript = transcript
                }
            )
        }
        .sheet(isPresented: $isShowingTranscript) {
            if let voiceTranscript {
                VoiceEntryTranscriptView(transcript: voiceTranscript) {
                    isShowingTranscript = false
                    isRecording = true
                }
            }
        }
        .sheet(isPresented: $isPresentingConsent) {
            VoiceEntryConsentView(onDecision: handleConsentDecision)
        }
        .alert(
            "Couldn't save",
            isPresented: Binding(get: { saveErrorMessage != nil }, set: { if !$0 { saveErrorMessage = nil } })
        ) {
            Button("OK", role: .cancel) { saveErrorMessage = nil }
        } message: {
            Text(saveErrorMessage ?? "")
        }
        .alert(
            "Couldn't save your choice",
            isPresented: Binding(get: { consentErrorMessage != nil }, set: { if !$0 { consentErrorMessage = nil } })
        ) {
            Button("OK", role: .cancel) { consentErrorMessage = nil }
        } message: {
            Text(consentErrorMessage ?? "")
        }
    }

    // MARK: Voice Entry consent

    /// The first time an Account with no persisted decision opens Add Entry, this presents
    /// `VoiceEntryConsentView` before the record control is ever shown — cloud transcription has
    /// no locale restriction of its own, so unlike before, this no longer depends on the device's
    /// spoken locale. An Account that already decided (either way) never sees it again —
    /// `voiceEntryConsent` reflects that decision straight away instead.
    private func loadVoiceEntryConsent() async {
        do {
            let status = try await consentStore.status(for: accountSession.accountID)
            voiceEntryConsent = status
            isPresentingConsent = status == nil
        } catch {
            // Fail closed: leave voiceEntryConsent nil and the sheet unpresented, so a network
            // hiccup hides the record control this visit rather than risk offering it (or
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

    // MARK: Fixed header

    /// "Record a Voice Entry" until one has completed once for this Entry, then "Show Voice Entry
    /// transcript" in its place — the transcript itself lives one tap away on
    /// `VoiceEntryTranscriptView` rather than inline on the form, which is also where "record
    /// again" lives once there's already a transcript to replace.
    private var recordRow: some View {
        Button(action: { voiceTranscript == nil ? (isRecording = true) : (isShowingTranscript = true) }) {
            HStack(spacing: CuratrSpacing.small) {
                Image(systemName: voiceTranscript == nil ? "mic.fill" : "doc.text.fill")
                Text(voiceTranscript == nil ? "Record a Voice Entry" : "Show Voice Entry transcript")
                    .font(.muli(14, bold: true))
            }
            .foregroundStyle(CuratrColor.black)
            .frame(maxWidth: .infinity)
            .padding(.vertical, CuratrSpacing.medium)
            .background(CuratrColor.white)
            .overlay(RoundedRectangle(cornerRadius: CuratrRadius.large).stroke(CuratrColor.border, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: CuratrRadius.large))
        }
        .buttonStyle(.curatr)
    }

    /// Name and Main Photo side by side, mirroring `NameDetailsPageView`'s own Name-plus-Image row.
    private var nameAndMainPhotoRow: some View {
        HStack(alignment: .bottom, spacing: CuratrSpacing.medium) {
            VStack(alignment: .leading, spacing: CuratrSpacing.small) {
                FieldLabel(text: "Name", isRequired: true)
                CuratrTextField(placeholder: "e.g. Padella", text: nameBinding)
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

    private var ratingField: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            FieldLabel(text: "Rating", isRequired: schema.ratingRequired)
            RatingFieldControl(rating: ratingBinding)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var ratingBinding: Binding<Double?> {
        Binding(get: { entry.rating }, set: { entry.setRating($0) })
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
