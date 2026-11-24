import SwiftUI

/// The create-List flow: three swipeable pages — Name/description/Rating, Fields, then
/// Visibility — presented as a sheet (a modal that pushes up from the bottom, iOS's default
/// sheet behaviour). Per the RN reference, only the page-dot indicator is a shared, fixed
/// overlay; each page carries its own `CreateListPageActions` (Back/Next/Create List) so that
/// row swipes with the page instead of staying put while content moves underneath it. That row
/// sits in a bar below the page's scroll view (`listFlowBar`), with room in it for the dots, and a
/// line along its top while there's more to scroll to. Ends in one `SchemaRepository.create` call, made here on
/// the last page — no individual page ever talks to the repository.
///
/// Opened from a Starter (#179), it starts with that Starter's Name, icon and Schema, every bit of it
/// editable; nothing is saved until Create List, and the List keeps no link back to the Starter. "Use
/// a Starter" on the first page fills it in from one later, asking first if that would replace
/// anything already filled in.
///
/// If the server refuses the List for the List limit (#249) — the Account met it after the flow
/// opened, or the check before couldn't be read — the paywall opens over the flow, which keeps
/// everything typed, and subscribing there saves the List.
struct CreateListFlowView: View {
    let repository: SchemaRepository
    var onSaved: (ListSummary) -> Void = { _ in }

    @Environment(\.dismiss) private var dismiss
    @Environment(PhotoUploads.self) private var photoUploads
    @Environment(\.profileRepository) private var profileRepository

    @State private var name = ""
    @State private var icon: ListIcon?
    @State private var cardColor = ListColor.defaultCard
    @State private var fontColor = ListColor.defaultFont
    @State private var description = ""
    @State private var draft = SchemaDraft()
    @State private var visibility: Visibility = .private
    @State private var writingStyle: WritingStyle = .justTheFacts
    @State private var currentPage = 0
    @State private var isSaving = false
    @State private var didSave = false
    /// The first time a save leaves a List Public, the Handle prompt shows before the flow closes.
    @State private var handlePrompt: OwnProfile?
    @State private var saveErrorMessage: String?
    @State private var isBrowsingStarters = false
    /// A Starter picked over something already filled in, waiting on "Replace?".
    @State private var starterToConfirm: Starter?
    @State private var isPresentingListLimitPaywall = false

    private let pageCount = 3

    init(repository: SchemaRepository, starter: Starter? = nil, onSaved: @escaping (ListSummary) -> Void = { _ in }) {
        self.repository = repository
        self.onSaved = onSaved
        if let starter {
            _name = State(initialValue: starter.name)
            _icon = State(initialValue: starter.icon)
            _cardColor = State(initialValue: starter.cardColor)
            _fontColor = State(initialValue: starter.fontColor)
            _draft = State(initialValue: starter.schema)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            CuratrModalHeader(title: "Create List", onClose: { dismiss() })
            ZStack(alignment: .bottom) {
                TabView(selection: $currentPage) {
                    NameDetailsPageView(
                        name: $name,
                        icon: $icon,
                        cardColor: $cardColor,
                        fontColor: $fontColor,
                        description: $description,
                        draft: $draft,
                        onNext: goNext,
                        onUseStarter: { isBrowsingStarters = true }
                    )
                    .tag(0)
                    FieldsPageView(draft: $draft, onBack: goBack, onNext: goNext)
                        .tag(1)
                    VisibilityPageView(
                        visibility: $visibility,
                        writingStyle: $writingStyle,
                        name: trimmedName,
                        fieldCount: draft.fields.count,
                        ratingSummary: ratingSummary,
                        placesSummary: placesSummary,
                        onBack: goBack,
                        actionTitle: isSaving ? "Saving…" : "Create List",
                        onSubmit: save,
                        canSubmit: canCreate
                    )
                    .tag(2)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                ListFlowPageIndicator(pageCount: pageCount, currentPage: currentPage)
                    .padding(.bottom, CreateListPageActions.height + CuratrSpacing.small)
            }
        }
        .background(CuratrColor.background)
        .onDisappear {
            if !didSave, let photoID = icon?.photoID {
                photoUploads.discard([photoID])
            }
        }
        .curatrErrorDialog("Couldn't save", message: $saveErrorMessage)
        .starterGallerySheet(isPresented: $isBrowsingStarters) { starter in
            if hasAnythingFilledIn {
                starterToConfirm = starter
            } else {
                fill(from: starter)
            }
        }
        .curatrDialog(
            "Replace with \(starterToConfirm?.name ?? "this Starter")?",
            isPresented: Binding(get: { starterToConfirm != nil }, set: { if !$0 { starterToConfirm = nil } }),
            message: "Its Name, icon and Fields take the place of what you've filled in.",
            actions: replaceActions(for: starterToConfirm)
        )
        .curatrSheet(isPresented: $isPresentingListLimitPaywall) {
            PaywallView(reason: .listLimit(nil)) {
                isPresentingListLimitPaywall = false
                save()
            }
        }
        .sheet(item: $handlePrompt, onDismiss: { dismiss() }) { own in
            HandleSheet(purpose: .firstPublic, own: own)
        }
    }

    /// Whether a Starter would overwrite something the user did — a description stays either way.
    private var hasAnythingFilledIn: Bool {
        !trimmedName.isEmpty || icon != nil || !draft.fields.isEmpty
            || cardColor != .defaultCard || fontColor != .defaultFont
    }

    /// The Starter is taken now, while the dialog is built: closing it clears `starterToConfirm`
    /// before Replace's action runs.
    private func replaceActions(for starter: Starter?) -> [CuratrDialogAction] {
        [
            CuratrDialogAction("Replace", role: .primary) {
                if let starter { fill(from: starter) }
            },
            .cancel(),
        ]
    }

    private func fill(from starter: Starter) {
        if let photoID = icon?.photoID {
            photoUploads.discard([photoID])
        }
        name = starter.name
        icon = starter.icon
        cardColor = starter.cardColor
        fontColor = starter.fontColor
        draft = starter.schema
    }

    private var canCreate: Bool {
        !trimmedName.isEmpty && draft.validate().isEmpty
    }

    private func goNext() {
        withAnimation { currentPage += 1 }
    }

    private func goBack() {
        withAnimation { currentPage -= 1 }
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var trimmedDescription: String {
        description.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var ratingSummary: String {
        guard draft.ratingEnabled else { return "Off" }
        return draft.ratingRequired ? "On, required" : "On"
    }

    private var placesSummary: String {
        guard draft.placesEnabled else { return "Off" }
        return draft.placesRequired ? "On, required" : "On"
    }

    private func save() {
        guard canCreate else { return }
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                let list = ListDetails(
                    name: trimmedName,
                    description: trimmedDescription,
                    visibility: visibility,
                    writingStyle: writingStyle,
                    icon: icon,
                    cardColor: cardColor,
                    fontColor: fontColor
                )
                let listID = try await repository.create(list: list, schema: draft)
                didSave = true
                uploadIconPhoto()
                onSaved(ListSummary(id: listID, details: list))
                if let own = await HandleSheet.isPromptDue(after: list.visibility, in: profileRepository) {
                    handlePrompt = own
                } else {
                    dismiss()
                }
            } catch SchemaRepositoryError.listLimitReached {
                isPresentingListLimitPaywall = true
            } catch {
                saveErrorMessage = error.localizedDescription
            }
        }
    }

    /// A photo icon's bytes can only be stored once the List naming them exists — row first, bytes
    /// second, as for an Entry's Photos. Not awaited: the upload outlives this sheet, and one that
    /// fails shows Retry on the icon wherever the List appears next.
    private func uploadIconPhoto() {
        guard let photoID = icon?.photoID else { return }
        Task { await photoUploads.upload([photoID]) }
    }
}
