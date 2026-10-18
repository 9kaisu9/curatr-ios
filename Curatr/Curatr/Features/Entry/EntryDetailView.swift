import SwiftUI

/// One Entry: its Name, Main Photo, Rating, Place, and every Field value, read through the List's
/// Schema as it was fetched on open. Viewing and editing are one screen, toggled by local state — `draft`
/// non-nil means editing — never a second route (the house idiom, Notes on #1).
///
/// Editing lays the Entry out against today's Schema (`EntryDraft(entry:schema:)`) and saves only
/// what `EntryDraft.validate(against:)` allows — the same rules as Add Entry, so an Entry recorded
/// before a Field became Required can't be saved until that Field is filled (#13). A Number Field's
/// bounds apply only to a value being changed: a stored value outside them shows, and saves, as it
/// is (ADR-0002).
///
/// `canEdit` false — a view grant-holder or Share Link Watcher — leaves only viewing: no Edit, no
/// Delete. The backend refuses those writes anyway; this keeps them from being offered. No
/// `entryRepository` at all — a link's preview, before anything is claimed or Watched — means the
/// same.
///
/// Anyone who can see the Entry can report it, the List's own owner included: an Entry carries no
/// authorship, and one an edit grant-holder added is exactly what an owner may need to tell Curatr
/// about rather than just delete (#24). A link's preview is the exception (`canReport` false): the
/// backend takes a Report only from someone who can see the List, which previewing isn't yet.
struct EntryDetailView: View {
    let schema: SchemaDraft
    let entryRepository: EntryRepository?
    /// The List holding the Entry, which is what a Report on it is sent through.
    let listID: ListID
    var canEdit = true
    var canReport = true
    /// Called after a save or delete lands, so the Entry list behind this screen can refetch.
    var onChanged: () -> Void = {}

    @Environment(\.dismiss) private var dismiss
    @Environment(PhotoUploads.self) private var photoUploads

    @State private var entry: Entry
    @State private var draft: EntryDraft?
    @State private var isSaving = false
    @State private var isDeleting = false
    @State private var isConfirmingDelete = false
    @State private var isReporting = false
    @State private var errorTitle = ""
    @State private var errorMessage: String?

    init(
        entry: Entry,
        schema: SchemaDraft,
        entryRepository: EntryRepository?,
        listID: ListID,
        canEdit: Bool = true,
        canReport: Bool = true,
        onChanged: @escaping () -> Void = {}
    ) {
        self.schema = schema
        self.entryRepository = entryRepository
        self.listID = listID
        self.canEdit = canEdit && entryRepository != nil
        self.canReport = canReport
        self.onChanged = onChanged
        _entry = State(initialValue: entry)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: CuratrSpacing.large) {
                if draft != nil {
                    editingContent
                } else {
                    viewingContent
                }
            }
            .padding(.horizontal, CuratrSpacing.screenHorizontal)
            .padding(.vertical, CuratrSpacing.large)
        }
        .background(CuratrColor.background)
        .navigationTitle(draft == nil ? entry.name : "Edit Entry")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(draft != nil)
        .toolbar { toolbar }
        .confirmationDialog("Delete this Entry?", isPresented: $isConfirmingDelete, titleVisibility: .visible) {
            Button("Delete Entry", role: .destructive, action: delete)
        } message: {
            Text("It will be removed from this List.")
        }
        .sheet(isPresented: $isReporting) {
            ReportView(subject: .entry(entry.id, in: listID), subjectName: entry.name)
        }
        .alert(
            errorTitle,
            isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
        ) {
            Button("OK", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if let draft {
            ToolbarItem(placement: .topBarLeading) {
                Button("Cancel") {
                    // Photos taken during this edit, never saved with it.
                    photoUploads.discard(draft.photoIDs.filter { !entry.photoIDs.contains($0) })
                    self.draft = nil
                }
                    .disabled(isSaving)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button(isSaving ? "Saving…" : "Save", action: save)
                    .bold()
                    .disabled(isSaving || !draft.validate(against: schema).isEmpty)
            }
        } else {
            if canEdit {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Edit") { draft = EntryDraft(entry: entry, schema: schema) }
                        .disabled(isDeleting)
                }
            }
            if canReport {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("Report Entry", systemImage: "flag") { isReporting = true }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel("More")
                }
            }
        }
    }

    // MARK: Viewing

    @ViewBuilder
    private var viewingContent: some View {
        HStack(alignment: .center, spacing: CuratrSpacing.medium) {
            MainPhotoThumbnail(photoID: entry.mainPhoto, size: 88)
            VStack(alignment: .leading, spacing: CuratrSpacing.small) {
                Text(entry.name)
                    .curatrText(.screenTitle)
                HStack(spacing: CuratrSpacing.small) {
                    if schema.ratingEnabled {
                        RatingBadge(rating: entry.rating)
                    }
                    if let place = shownPlace {
                        PlaceAddressPill(place: place)
                    }
                }
            }
        }
        ForEach(schema.fields) { field in
            VStack(alignment: .leading, spacing: CuratrSpacing.xs) {
                Text(field.displayName)
                    .curatrText(.label)
                if let photoIDs = entry.fieldValues[field.id]?.photoIDs {
                    PhotoFieldValueRow(photoIDs: photoIDs)
                } else {
                    Text(entry.fieldValues[field.id].flatMap { $0.displayText(in: field) } ?? "—")
                        .curatrText(.body)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            // An eyebrow name sits tight on its own value, so the room goes between Fields:
            // each name/value pair reads as one unit rather than a run of alternating lines.
            .padding(.top, CuratrSpacing.small)
        }
        if let place = shownPlace {
            PlaceMap(place: place)
                .padding(.top, CuratrSpacing.small)
        }
        if canEdit {
            CuratrPillButton(title: isDeleting ? "Deleting…" : "Delete Entry", filled: false) {
                isConfirmingDelete = true
            }
            .disabled(isDeleting)
            .padding(.top, CuratrSpacing.large)
        }
    }

    /// The Entry's Place, while its List uses Places.
    private var shownPlace: Place? {
        schema.placesEnabled ? entry.place : nil
    }

    // MARK: Editing

    @ViewBuilder
    private var editingContent: some View {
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
        if schema.ratingEnabled {
            VStack(alignment: .leading, spacing: CuratrSpacing.small) {
                FieldLabel(text: "Rating", isRequired: schema.ratingRequired)
                RatingFieldControl(rating: ratingBinding)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        if schema.placesEnabled {
            PlaceFormRow(place: placeBinding)
        }
        ForEach(schema.fields) { field in
            FieldValueRowView(field: field, value: fieldValueBinding(for: field))
        }
        if let missingNote {
            Text(missingNote)
                .curatrText(.caption, color: CuratrColor.error)
        }
    }

    /// Unlike on Add Entry, a missing required value here may be one the user never left out — the
    /// Field became Required after this Entry was recorded — so say which, rather than only
    /// disabling Save.
    private var missingNote: String? {
        guard let draft else { return nil }
        let missing = draft.validate(against: schema).compactMap { issue -> String? in
            switch issue {
            case .blankName: nil
            case .missingRating: "Rating"
            case let .missingRequiredField(fieldID): schema.fields.first { $0.id == fieldID }?.displayName
            }
        }
        guard !missing.isEmpty else { return nil }
        return "Fill in \(missing.joined(separator: ", ")) to save."
    }

    private var nameBinding: Binding<String> {
        Binding(get: { draft?.name ?? "" }, set: { draft?.setName($0) })
    }

    private var mainPhotoBinding: Binding<PhotoID?> {
        Binding(get: { draft?.mainPhoto }, set: { draft?.setMainPhoto($0) })
    }

    private var ratingBinding: Binding<Double?> {
        Binding(get: { draft?.rating }, set: { draft?.setRating($0) })
    }

    private var placeBinding: Binding<Place?> {
        Binding(get: { draft?.place }, set: { draft?.setPlace($0) })
    }

    private func fieldValueBinding(for field: FieldDraft) -> Binding<FieldValue?> {
        Binding(
            get: { draft?.fieldValue(for: field.id)?.value },
            set: { draft?.setFieldValue($0, for: field.id) }
        )
    }

    // MARK: Save and delete

    private func save() {
        guard let entryRepository, let draft, draft.validate(against: schema).isEmpty else { return }
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                try await entryRepository.update(entry: draft)
                entry = entry.updated(with: draft)
                self.draft = nil
                // As on Add Entry: the edit is saved, and the Photos it added upload after it.
                let photoIDs = draft.photoIDs
                Task { await photoUploads.upload(photoIDs) }
                onChanged()
            } catch {
                errorTitle = "Couldn't save"
                errorMessage = error.localizedDescription
            }
        }
    }

    private func delete() {
        guard let entryRepository else { return }
        isDeleting = true
        Task {
            defer { isDeleting = false }
            do {
                try await entryRepository.delete(entryID: entry.id)
                onChanged()
                dismiss()
            } catch {
                errorTitle = "Couldn't delete"
                errorMessage = error.localizedDescription
            }
        }
    }
}
