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
/// "Describe a List" (#245) fills it in the same way from a List Proposal: the user says or types
/// the idea, AI proposes a Name, symbol, description, Rating, Place and Fields, and describing again
/// replaces it. Visibility, card colour and Writing Style stay at the builder's defaults. Nothing it
/// proposes is required, and the List keeps no link back to it. When no proposal comes back, the
/// builder says so and is left as it was; the description stays for another try.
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
    @Environment(\.listProposals) private var listProposals

    @State private var name = ""
    @State private var icon: ListIcon?
    @State private var cardColor = ListColor.defaultCard
    @State private var secondColor: ListColor?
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
    /// Describe a List (#245): kept here, not on its sheet, so a description that didn't work is
    /// still there the next time.
    @State private var listDescription = ""
    @State private var isDescribing = false
    @State private var isAskingDescribeConsent = false
    /// Set as the consent sheet closes having said yes, so Describe a List opens once it's gone.
    @State private var opensDescribeAfterConsent = false
    @State private var proposalResult: Result<ListProposal, ListProposerError>?
    @State private var hasProposal = false
    @State private var proposalMessage: String?
    @State private var consentErrorMessage: String?
    /// Opened from "Describe a List" beside the Starters: Describe a List comes straight up.
    private let describesFirst: Bool

    private let pageCount = 3

    init(
        repository: SchemaRepository,
        prefill: ListPrefill? = nil,
        describesFirst: Bool = false,
        onSaved: @escaping (ListSummary) -> Void = { _ in }
    ) {
        self.repository = repository
        self.onSaved = onSaved
        self.describesFirst = describesFirst
        if let prefill {
            _name = State(initialValue: prefill.name)
            _icon = State(initialValue: prefill.icon)
            _cardColor = State(initialValue: prefill.cardColor)
            _description = State(initialValue: prefill.description ?? "")
            _draft = State(initialValue: prefill.schema)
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
                        secondColor: $secondColor,
                        description: $description,
                        draft: $draft,
                        onNext: goNext,
                        onUseStarter: { isBrowsingStarters = true },
                        describe: .init(
                            title: hasProposal ? "Describe Again" : "Describe a List",
                            message: proposalMessage,
                            action: beginDescribing
                        )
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
                fill(from: ListPrefill(starter: starter))
            }
        }
        .curatrSheet(isPresented: $isAskingDescribeConsent, onDismiss: {
            if opensDescribeAfterConsent {
                opensDescribeAfterConsent = false
                isDescribing = true
            }
        }) {
            VoiceEntryConsentView(title: "Describe a List", onDecision: recordDescribeConsent)
        }
        .curatrSheet(isPresented: $isDescribing, onDismiss: applyProposalResult) {
            DescribeListView(text: $listDescription, onClose: { isDescribing = false }) { result in
                proposalResult = result
                isDescribing = false
            }
        }
        .curatrErrorDialog("Couldn't save your answer", message: $consentErrorMessage)
        .task {
            if describesFirst { beginDescribing() }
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
            || cardColor != .defaultCard || secondColor != nil
    }

    /// The Starter is taken now, while the dialog is built: closing it clears `starterToConfirm`
    /// before Replace's action runs.
    private func replaceActions(for starter: Starter?) -> [CuratrDialogAction] {
        [
            CuratrDialogAction("Replace", role: .primary) {
                if let starter { fill(from: ListPrefill(starter: starter)) }
            },
            .cancel(),
        ]
    }

    /// A Starter's or a List Proposal's Name, icon, colour and Schema in place of what's here.
    private func fill(from prefill: ListPrefill) {
        if let photoID = icon?.photoID {
            photoUploads.discard([photoID])
        }
        name = prefill.name
        icon = prefill.icon
        cardColor = prefill.cardColor
        secondColor = nil
        if let description = prefill.description {
            self.description = description
        }
        draft = prefill.schema
    }

    // MARK: Describe a List

    /// Asks for consent first unless the Account accepted it as worded now — an acceptance of the
    /// old, Voice Entry-only wording is asked again. If the answer can't be read, it asks.
    private func beginDescribing() {
        Task {
            if (try? await listProposals.isConsented()) == true {
                isDescribing = true
            } else {
                isAskingDescribeConsent = true
            }
        }
    }

    /// "Not Now" returns to Create List as it was; Describe a List asks again next time it's tapped.
    private func recordDescribeConsent(_ accepted: Bool) {
        Task {
            do {
                try await listProposals.recordConsent(accepted)
                opensDescribeAfterConsent = accepted
                isAskingDescribeConsent = false
            } catch {
                consentErrorMessage = VoiceEntryConsentError.notSaved.localizedDescription
            }
        }
    }

    /// Runs once Describe a List has gone. A proposal replaces whatever is filled in — describing is
    /// asking for that — and the first page shows it. Without one, the builder says why and is left
    /// as it was.
    private func applyProposalResult() {
        guard let result = proposalResult else { return }
        proposalResult = nil
        switch result {
        case .success(let proposal):
            fill(from: ListPrefill(proposal: proposal))
            hasProposal = true
            proposalMessage = nil
            withAnimation { currentPage = 0 }
        case .failure(let error):
            proposalMessage = error.localizedDescription
        }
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
                    secondColor: secondColor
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
