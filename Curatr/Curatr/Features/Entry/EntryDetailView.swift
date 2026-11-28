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
/// While viewing, the Entry opens on its Main Photo, edge to edge, and its Name large beneath it
/// (`EntryHeader`). The nav bar's buttons float over it (`isFloating`), and the bar takes its title
/// back once the Name has scrolled up under it. They are the Favorite
/// toggle (#192) and a "⋯" menu of the rest: Edit, Report, and Delete. The toggle sets or clears
/// the mark with one tap. That isn't an edit: it changes only the mark, shows at once, and undoes
/// itself if the save fails. Edit mode has no Favorite of its own: the mark is set only from here,
/// and an edit saves it as it was.
///
/// `canEdit` false — a view grant-holder or Share Link Watcher — leaves only viewing: no Edit, no
/// Delete, and the Favorite mark, on a Favorite, as a badge rather than a toggle. The backend refuses those writes
/// anyway; this keeps them from being offered. No `entryRepository` at all — a link's preview,
/// before anything is claimed or Watched — means the same.
///
/// Opened by Edit Entry from a row's long-press (`startsEditing`), the screen is the edit alone:
/// Save or Cancel goes back to the row, rather than on to viewing the Entry.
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
    /// Goes back to the List behind this screen shown as a map, on this Entry — offered beside
    /// Apple Maps and Google Maps wherever its Place is. nil where there's no List map to go back to.
    var showOnListMap: ((Entry) -> Void)?
    /// Opened straight into editing, from a row's Edit Entry: ending the edit goes back. Ignored
    /// where the Entry can't be edited, which then opens for viewing as usual.
    private let startsEditing: Bool

    @Environment(\.dismiss) private var dismiss
    /// The List's colours, from the screen that opened this one (`ListColorPair.page`).
    @Environment(\.curatrPage) private var page
    @Environment(PhotoUploads.self) private var photoUploads

    @State private var entry: Entry
    @State private var draft: EntryDraft?
    @State private var isSaving = false
    @State private var isDeleting = false
    @State private var isConfirmingDelete = false
    @State private var isReporting = false
    /// The Photo open full screen, if any (`photoViewer`).
    @State private var viewedPhoto: PhotoID?
    /// The Favorite toggle's saves, in tap order. nil with no `entryRepository`.
    @State private var favoriteSaves: FavoriteSaves?
    @State private var errorTitle = ""
    @State private var errorMessage: String?
    /// Where the floating nav bar ends, and how tall the status bar above it is: what
    /// `EntryHeader` lays its photo out against.
    @State private var barBottom: CGFloat = 0
    @State private var statusBarHeight: CGFloat = 0
    /// Whether the Entry's Name has scrolled up under the nav bar, which then shows it instead.
    @State private var isNameUnderBar = false
    /// PROTOTYPE: which content-area variant shows (`EntryContentPrototype.swift`).
    @AppStorage("protoEntryVariant") private var protoVariant: EntryContentVariant = .current

    init(
        entry: Entry,
        schema: SchemaDraft,
        entryRepository: EntryRepository?,
        listID: ListID,
        canEdit: Bool = true,
        canReport: Bool = true,
        onChanged: @escaping () -> Void = {},
        showOnListMap: ((Entry) -> Void)? = nil,
        startsEditing: Bool = false
    ) {
        self.schema = schema
        self.entryRepository = entryRepository
        _favoriteSaves = State(initialValue: entryRepository.map(FavoriteSaves.init))
        self.listID = listID
        self.canEdit = canEdit && entryRepository != nil
        self.canReport = canReport
        self.onChanged = onChanged
        self.showOnListMap = showOnListMap
        _entry = State(initialValue: entry)
        self.startsEditing = startsEditing && self.canEdit
        _draft = State(initialValue: self.startsEditing ? EntryDraft(entry: entry, schema: schema) : nil)
    }

    /// Only the owner ever sees a held Entry, so only the owner ever sees this: what happened, and
    /// where to ask or appeal — never who reported it (CONTEXT.md, Report).
    private var heldBanner: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            Label("This Entry is hidden", systemImage: "eye.slash")
                .curatrText(.rowTitle)
            Text("After a Report that it shows an intimate image shared without consent, only you can see this Entry while we look into it.")
                .curatrText(.body)
                .fixedSize(horizontal: false, vertical: true)
            if let mail = URL(string: "mailto:\(ModerationNotice.contactEmail)") {
                Link("Questions or an appeal? \(ModerationNotice.contactEmail)", destination: mail)
                    .curatrText(.control)
                    .underline()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(CuratrSpacing.cardPadding)
        .curatrShape(.panel, fill: CuratrColor.tintedSurface)
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: CuratrSpacing.large) {
                    if draft == nil {
                        EntryHeader(
                            entry: entry,
                            schema: schema,
                            barBottom: barBottom,
                            statusBarHeight: statusBarHeight,
                            isNameUnderBar: $isNameUnderBar,
                            showOnListMap: showOnListMapAction,
                            onOpenPhoto: { viewedPhoto = $0 }
                        )
                        // Out of the Fields' margins, so the photo runs edge to edge.
                        .padding(.horizontal, -CuratrSpacing.screenHorizontal)
                    }
                    if entry.isHeld {
                        heldBanner
                    }
                    if draft != nil {
                        editingContent
                    } else {
                        EntryContentProto(
                            variant: protoVariant, entry: entry, schema: schema, place: shownPlace,
                            showOnListMap: showOnListMapAction, onOpenPhoto: { viewedPhoto = $0 },
                            current: AnyView(viewingContent)
                        )
                    }
                }
                .padding(.horizontal, CuratrSpacing.screenHorizontal)
                .padding(.top, draft == nil ? 0 : CuratrSpacing.large)
                .padding(.bottom, CuratrSpacing.large + 64)
            }
            #if DEBUG
            .overlay(alignment: .bottom) {
                if draft == nil { EntryContentVariantSwitcher(variant: $protoVariant) }
            }
            #endif
            .curatrScrollEdgeLine(isEnabled: draft != nil, atBottom: true)
            // While viewing, up under the floating bar and the status bar, which draw over the photo;
            // the bar draws its own line once revealed.
            .ignoresSafeArea(edges: draft == nil ? .top : [])
            .background(page.background)
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { barBottom = $0 }
            if draft != nil {
                editingBar
            }
        }
        .curatrNavBar(
            draft == nil ? entry.name : "Edit Entry",
            isFloating: draft == nil,
            isRevealed: isNameUnderBar,
            leading: { navBarLeading },
            trailing: { navBarTrailing }
        )
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { statusBarHeight = $0 }
        // Mid-edit, leaving is Cancel's job: this keeps an edge-swipe from popping the screen and
        // dropping the edit, as it did under the system bar.
        .navigationBarBackButtonHidden(draft != nil)
        .curatrActionSheet(
            "Delete this Entry?",
            isPresented: $isConfirmingDelete,
            message: "It will be removed from this List.",
            actions: [CuratrDialogAction("Delete Entry", role: .destructive, action: delete)]
        )
        .curatrSheet(isPresented: $isReporting) {
            ReportView(subject: .entry(entry.id, in: listID), subjectName: entry.name)
        }
        .curatrErrorDialog(errorTitle, message: $errorMessage)
        .photoViewer(viewablePhotos, shown: $viewedPhoto)
    }

    @ViewBuilder
    private var navBarLeading: some View {
        if draft == nil {
            CuratrBackButton()
        }
    }

    /// Mid-edit, Cancel and Save, in a bar below the form as on Add Entry rather than up in the
    /// nav bar.
    @ViewBuilder
    private var editingBar: some View {
        if let draft {
            CreateListPageActions(
                primaryTitle: isSaving ? "Saving…" : "Save",
                primaryAction: save,
                primaryDisabled: isSaving || !draft.validate(against: schema).isEmpty
            ) {
                CuratrPillButton(title: "Cancel", filled: false, fillWidth: true) {
                    // Photos taken during this edit, never saved with it.
                    photoUploads.discard(draft.photoIDs.filter { !entry.photoIDs.contains($0) })
                    endEditing()
                }
                .disabled(isSaving)
            }
            .background(page.background)
            // Editing has no header to say, and the bar's ground is the page's.
            .curatrStatusBar(page.statusBar)
        }
    }

    @ViewBuilder
    private var navBarTrailing: some View {
        if draft == nil {
            if canEdit {
                FavoriteToggle(isFavorite: Binding(get: { entry.isFavorite }, set: setFavorite))
                    .disabled(isDeleting)
            } else if entry.isFavorite {
                CuratrIconFace(systemImage: FavoriteMark.glyph)
                    .accessibilityLabel("Favorite")
                    .accessibilityIdentifier("FavoriteBadge")
            }
            if !moreMenuItems.isEmpty {
                CuratrMoreMenu(items: moreMenuItems)
                    .disabled(isDeleting)
            }
        }
    }

    private var moreMenuItems: [CuratrMenuItem] {
        var items: [CuratrMenuItem] = []
        if canEdit {
            items.append(CuratrMenuItem("Edit Entry", systemImage: "pencil") {
                draft = EntryDraft(entry: entry, schema: schema)
            })
        }
        if canReport {
            items.append(CuratrMenuItem("Report Entry", systemImage: "flag") { isReporting = true })
        }
        if canEdit {
            items.append(CuratrMenuItem("Delete Entry", systemImage: "trash", role: .destructive) {
                isConfirmingDelete = true
            })
        }
        return items
    }

    // MARK: Viewing

    @ViewBuilder
    private var viewingContent: some View {
        if !schema.fields.isEmpty {
            VStack(alignment: .leading, spacing: CuratrSpacing.large) {
                ForEach(schema.fields) { field in
                    // A name sits tight on its own value and a line parts it from the next, so each
                    // name/value pair reads as one unit rather than a run of alternating lines.
                    if field.id != schema.fields.first?.id {
                        Rectangle()
                            .fill(page.faint)
                            .frame(height: 1)
                    }
                    VStack(alignment: .leading, spacing: CuratrSpacing.xs) {
                        Text(field.displayName)
                            .curatrText(.rowTitle)
                        if let photoIDs = entry.fieldValues[field.id]?.photoIDs {
                            PhotoFieldValueRow(photoIDs: photoIDs) { viewedPhoto = $0 }
                        } else {
                            Text(entry.fieldValues[field.id].flatMap { $0.displayText(in: field) } ?? "—")
                                .curatrText(.body)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.top, CuratrSpacing.small)
        }
        if let place = shownPlace {
            PlaceMap(place: place, showOnListMap: showOnListMapAction)
                .padding(.top, CuratrSpacing.small)
        }
    }

    private var shownPlace: Place? {
        entry.place(in: schema)
    }

    /// Hands back the Entry as this screen has it — an edit included — not as the List opened it.
    private var showOnListMapAction: (() -> Void)? {
        showOnListMap.map { show in { show(entry) } }
    }

    /// Every Photo the Entry shows, in the order it shows them, for paging through full screen
    /// from whichever was tapped: the Main Photo, then each Photo Field's in the Schema's order.
    private var viewablePhotos: [PhotoID] {
        [entry.mainPhoto].compactMap { $0 } + schema.fields.flatMap { entry.fieldValues[$0.id]?.photoIDs ?? [] }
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
        RatingAndPlaceRow(schema: schema, rating: ratingBinding, place: placeBinding)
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
            case .missingPlace: "Place"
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
                endEditing()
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

    private func endEditing() {
        if startsEditing {
            dismiss()
        } else {
            draft = nil
        }
    }

    /// The one-tap toggle (`FavoriteSaves`): shown at once, saved on its own, apart from any edit,
    /// and put back with the reason if the save fails.
    private func setFavorite(_ isFavorite: Bool) {
        favoriteSaves?.set(
            isFavorite,
            entryID: entry.id,
            read: { entry.isFavorite },
            write: { entry.isFavorite = $0 },
            onSaved: onChanged,
            onFailure: { error in
                errorTitle = "Couldn't save"
                errorMessage = error.localizedDescription
            }
        )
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
