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
    let entryExtractor: EntryExtractor
    var onSaved: () -> Void = {}

    @Environment(\.dismiss) private var dismiss

    @State private var entry: EntryDraft
    @State private var isSaving = false
    @State private var saveErrorMessage: String?
    @State private var recorder = VoiceEntryRecorder()
    @State private var isRecording = false

    init(
        listID: ListID,
        schema: SchemaDraft,
        entryRepository: EntryRepository,
        entryExtractor: EntryExtractor,
        onSaved: @escaping () -> Void = {}
    ) {
        self.listID = listID
        self.schema = schema
        self.entryRepository = entryRepository
        self.entryExtractor = entryExtractor
        self.onSaved = onSaved
        self._entry = State(initialValue: EntryDraft(schema: schema))
    }

    var body: some View {
        VStack(spacing: 0) {
            CuratrModalHeader(title: "Add Entry", onClose: { dismiss() }, closeButtonBackground: CuratrColor.primary)
            ZStack(alignment: .bottom) {
                ScrollView {
                    VStack(alignment: .leading, spacing: CuratrSpacing.large) {
                        if VoiceEntryLocale.isSupported(.current) {
                            recordRow
                        }
                        nameField
                        mainPhotoField
                        if schema.ratingEnabled {
                            ratingField
                        }
                        ForEach(schema.fields) { field in
                            FieldValueRowView(
                                field: field,
                                value: fieldValueBinding(for: field),
                                isProposed: entry.fieldValue(for: field.id)?.wasProposedByVoice ?? false
                            )
                        }
                    }
                    .padding(.horizontal, CuratrSpacing.screenHorizontal)
                    .padding(.top, CuratrSpacing.section)
                    .padding(.bottom, CuratrSpacing.floatingControlsClearance)
                }
                .background(CuratrColor.background)
                saveRow
            }
        }
        .background(CuratrColor.background)
        .overlay(TopRoundedBorder(radius: CuratrRadius.large).stroke(CuratrColor.border, lineWidth: 1))
        .presentationCornerRadius(CuratrRadius.large)
        .sheet(isPresented: $isRecording) {
            VoiceEntryRecordingView(
                recorder: recorder,
                schema: schema,
                extractor: entryExtractor,
                onProposed: { proposed in entry = proposed }
            )
        }
        .alert(
            "Couldn't save",
            isPresented: Binding(get: { saveErrorMessage != nil }, set: { if !$0 { saveErrorMessage = nil } })
        ) {
            Button("OK", role: .cancel) { saveErrorMessage = nil }
        } message: {
            Text(saveErrorMessage ?? "")
        }
    }

    // MARK: Fixed header

    private var recordRow: some View {
        Button(action: { isRecording = true }) {
            HStack(spacing: CuratrSpacing.small) {
                Image(systemName: "mic.fill")
                Text("Record a Voice Entry")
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

    private var nameField: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            Text("Name")
                .font(.muli(13, bold: true))
                .foregroundStyle(CuratrColor.gray)
            CuratrTextField(placeholder: "e.g. Padella", text: nameBinding)
            if entry.nameWasProposedByVoice {
                ProposedByVoiceLabel(text: "Proposed by Voice Entry — worth double-checking")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var nameBinding: Binding<String> {
        Binding(get: { entry.name }, set: { entry.setName($0) })
    }

    private var mainPhotoField: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            Text("Main Photo")
                .font(.muli(13, bold: true))
                .foregroundStyle(CuratrColor.gray)
            PhotoPlaceholderView(label: "Main Photo")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var ratingField: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            Text("Rating")
                .font(.muli(13, bold: true))
                .foregroundStyle(CuratrColor.gray)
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

    private var saveRow: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            if let blockingMessage {
                Text(blockingMessage)
                    .font(.muli(13))
                    .foregroundStyle(CuratrColor.gray)
                    .padding(.horizontal, CuratrSpacing.screenHorizontal)
            }
            CuratrPillButton(title: isSaving ? "Saving…" : "Save", fillWidth: true, action: save)
                .disabled(!canSave)
                .opacity(canSave ? 1 : 0.5)
                .padding(.horizontal, CuratrSpacing.screenHorizontal)
                .padding(.bottom, CuratrSpacing.large)
        }
        .padding(.top, CuratrSpacing.medium)
        .background(CuratrColor.background)
    }

    private var issues: [EntryDraftIssue] {
        entry.validate(against: schema)
    }

    private var canSave: Bool {
        issues.isEmpty
    }

    /// Names which Field is blocking Save (story 17) — never anything about how its value arrived.
    private var blockingMessage: String? {
        guard let issue = issues.first else { return nil }
        switch issue {
        case .blankName:
            return "Name can't be blank."
        case .missingRating:
            return "Rating is required."
        case .missingRequiredField(let fieldID):
            let name = schema.fields.first { $0.id == fieldID }?.displayName ?? "This field"
            return "\(name) is required."
        }
    }

    private func save() {
        guard canSave else { return }
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                _ = try await entryRepository.save(entry: entry, to: listID)
                onSaved()
                dismiss()
            } catch {
                saveErrorMessage = error.localizedDescription
            }
        }
    }
}
