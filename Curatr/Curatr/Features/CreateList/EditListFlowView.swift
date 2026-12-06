import SwiftUI

/// Editing an existing List: the same three-page wizard as `CreateListFlowView` — Name/
/// description/icon/Rating, Fields, Visibility — reusing its exact page components and chrome.
/// Pre-filled by `SchemaRepository.loadListDetails` and `load`, and saved back through
/// `saveListDetails` and `save` independently: per ADR-0008, a List's identity and its Schema are
/// edited alongside each other in one screen but remain separate concepts, so both saves are
/// always attempted and either can fail without the other being silently skipped. Every edit-time
/// Schema rule — the Type lock, the Multi-Select widen shortcut — lives on
/// `SchemaDraft`/`FieldDraft` themselves; this view only loads, renders and saves.
struct EditListFlowView: View {
    let listID: ListID
    let repository: SchemaRepository
    var onSaved: () -> Void = {}
    /// Called once Delete List, from inside the flow, has deleted the List — before the flow closes.
    var onDeleted: () -> Void = {}

    @Environment(\.dismiss) private var dismiss
    @Environment(PhotoUploads.self) private var photoUploads
    @Environment(\.profileRepository) private var profileRepository

    @State private var name = ""
    @State private var icon: ListIcon?
    @State private var cardColor = ListColor.defaultCard
    @State private var secondColor: ListColor?
    /// Not drawn or edited, only saved back as it was (ADR-0018).
    @State private var fontColor = ListColor.defaultFont
    @State private var description = ""
    @State private var draft = SchemaDraft()
    @State private var visibility: Visibility = .private
    @State private var writingStyle: WritingStyle = .justTheFacts
    /// Visibility as last loaded or saved — what decides whether a Share Link exists to regenerate,
    /// as opposed to `visibility`, which is the unsaved selection.
    @State private var storedVisibility: Visibility = .private
    /// The Name as last loaded or saved, for the delete confirmation — not an unsaved edit.
    @State private var storedName = ""
    @State private var isConfirmingRegenerate = false
    @State private var isRegenerating = false
    @State private var regenerateErrorMessage: String?
    @State private var didRegenerate = false
    @State private var deletingList: ListSummary?
    @State private var currentPage = 0
    @State private var isLoaded = false
    @State private var isSaving = false
    @State private var didSave = false
    /// The first time a save leaves a List Public, the Handle prompt shows before the flow closes.
    @State private var handlePrompt: OwnProfile?
    @State private var loadErrorMessage: String?
    @State private var saveErrorMessage: String?

    private let pageCount = 3

    var body: some View {
        VStack(spacing: 0) {
            CuratrModalHeader(title: "Edit List", onClose: { dismiss() })
            if isLoaded {
                loadedBody
            } else {
                Spacer()
                ProgressView()
                Spacer()
            }
        }
        .background(CuratrColor.background)
        .onDisappear {
            if !didSave, let photoID = icon?.photoID {
                photoUploads.discard([photoID])
            }
        }
        .task { await load() }
        .curatrDialog(
            "Couldn't load List",
            isPresented: Binding(get: { loadErrorMessage != nil }, set: { if !$0 { loadErrorMessage = nil } }),
            message: loadErrorMessage,
            actions: [.cancel("OK") { dismiss() }]
        )
        .curatrErrorDialog("Couldn't save", message: $saveErrorMessage)
        .sheet(item: $handlePrompt, onDismiss: { dismiss() }) { own in
            HandleSheet(purpose: .firstPublic, own: own)
        }
        .curatrActionSheet(
            "Regenerate Share Link?",
            isPresented: $isConfirmingRegenerate,
            message: "Everyone holding the current link loses access. This can't be undone.",
            actions: [CuratrDialogAction("Regenerate", role: .destructive, action: regenerateShareLink)]
        )
        .curatrErrorDialog("Couldn't regenerate", message: $regenerateErrorMessage)
        .deleteListConfirmation($deletingList, repository: repository) {
            onDeleted()
            dismiss()
        }
        .curatrDialog(
            "Share Link regenerated",
            isPresented: $didRegenerate,
            message: "The old link no longer works.",
            actions: [.cancel("OK")]
        )
    }

    private var loadedBody: some View {
        ZStack(alignment: .bottom) {
            TabView(selection: $currentPage) {
                NameDetailsPageView(
                    name: $name,
                    icon: $icon,
                    cardColor: $cardColor,
                    secondColor: $secondColor,
                    description: $description,
                    draft: $draft,
                    onNext: goNext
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
                    actionTitle: isSaving ? "Saving…" : "Save",
                    onSubmit: save,
                    canSubmit: canSave,
                    onRegenerateShareLink: storedVisibility == .public
                        ? { isConfirmingRegenerate = true }
                        : nil,
                    onDeleteList: { deletingList = ListSummary(id: listID, details: ListDetails(name: storedName)) }
                )
                .tag(2)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            ListFlowPageIndicator(pageCount: pageCount, currentPage: currentPage)
                .padding(.bottom, CreateListPageActions.height + CuratrSpacing.small)
        }
    }

    private var canSave: Bool {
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

    private func load() async {
        do {
            let details = try await repository.loadListDetails(listID: listID)
            let schema = try await repository.load(listID: listID)
            name = details.name
            icon = details.icon
            cardColor = details.cardColor
            secondColor = details.secondColor
            fontColor = details.fontColor
            description = details.description
            visibility = details.visibility
            writingStyle = details.writingStyle
            storedVisibility = details.visibility
            storedName = details.name
            draft = schema
            isLoaded = true
        } catch {
            if let message = error.loadFailureMessage { loadErrorMessage = message }
        }
    }

    /// Both saves are always attempted, independently of one another (ADR-0008) — a failure in
    /// one is reported without skipping the other.
    private func save() {
        guard canSave else { return }
        isSaving = true
        Task {
            defer { isSaving = false }
            let details = ListDetails(
                name: trimmedName,
                description: trimmedDescription,
                visibility: visibility,
                writingStyle: writingStyle,
                icon: icon,
                cardColor: cardColor,
                fontColor: fontColor,
                secondColor: secondColor
            )
            var firstError: Error?
            do {
                try await repository.saveListDetails(details, for: listID)
                storedVisibility = details.visibility
                storedName = details.name
                didSave = true
                uploadIconPhoto()
            } catch {
                firstError = error
            }
            do {
                try await repository.save(schema: draft, for: listID)
            } catch {
                firstError = firstError ?? error
            }
            if let firstError {
                saveErrorMessage = firstError.localizedDescription
            } else {
                onSaved()
                if let own = await HandleSheet.isPromptDue(after: details.visibility, in: profileRepository) {
                    handlePrompt = own
                } else {
                    dismiss()
                }
            }
        }
    }

    /// Immediate, unlike everything else on these pages: it doesn't wait for Save, since it acts on
    /// the token already stored rather than on anything being edited here.
    private func regenerateShareLink() {
        guard !isRegenerating else { return }
        isRegenerating = true
        Task {
            defer { isRegenerating = false }
            do {
                try await repository.regenerateShareLink(for: listID)
                didRegenerate = true
            } catch {
                regenerateErrorMessage = error.localizedDescription
            }
        }
    }

    /// As `CreateListFlowView`'s: the bytes follow the saved List row. A photo icon already stored
    /// isn't staged on this device, so `upload` skips it.
    private func uploadIconPhoto() {
        guard let photoID = icon?.photoID else { return }
        Task { await photoUploads.upload([photoID]) }
    }
}
