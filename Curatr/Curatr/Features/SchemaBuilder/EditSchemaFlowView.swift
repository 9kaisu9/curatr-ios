import SwiftUI

/// Editing an existing List's Schema: pre-filled by `SchemaRepository.load`, rendered through the
/// same `RatingSectionView`/`SchemaFieldListView` building blocks as creation, and saved back
/// with `SchemaRepository.save`. Every edit-time rule — the Type lock, the Multi-Select widen
/// shortcut — lives on `SchemaDraft`/`FieldDraft` themselves; this view only loads, renders and
/// saves. One screen, not the create flow's three pages: a List's Name and Visibility aren't part
/// of its Schema, so editing one never touches them.
struct EditSchemaFlowView: View {
    let listID: ListID
    let repository: SchemaRepository
    var onSaved: () -> Void = {}

    @Environment(\.dismiss) private var dismiss

    @State private var draft = SchemaDraft()
    @State private var isLoaded = false
    @State private var expandedFieldIDs: Set<FieldDraft.ID> = []
    @State private var isSaving = false
    @State private var loadErrorMessage: String?
    @State private var saveErrorMessage: String?

    var body: some View {
        VStack(spacing: 0) {
            CuratrModalHeader(title: "Edit Schema", onClose: { dismiss() })
            if isLoaded {
                loadedBody
            } else {
                Spacer()
                ProgressView()
                Spacer()
            }
        }
        .background(CuratrColor.background)
        .task { await load() }
        .alert(
            "Couldn't load Schema",
            isPresented: Binding(get: { loadErrorMessage != nil }, set: { if !$0 { loadErrorMessage = nil } })
        ) {
            Button("OK", role: .cancel) { dismiss() }
        } message: {
            Text(loadErrorMessage ?? "")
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

    private var loadedBody: some View {
        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(alignment: .leading, spacing: CuratrSpacing.large) {
                    RatingSectionView(draft: $draft)
                    SchemaFieldListView(draft: $draft, expandedFieldIDs: $expandedFieldIDs)
                }
                .padding(.horizontal, CuratrSpacing.screenHorizontal)
                .padding(.top, CuratrSpacing.section)
                .padding(.bottom, CuratrSpacing.floatingControlsClearance)
            }
            CreateListPageActions(
                primaryTitle: isSaving ? "Saving…" : "Save",
                primaryAction: save,
                primaryDisabled: !canSave
            )
        }
    }

    private var canSave: Bool {
        draft.validate().isEmpty
    }

    private func load() async {
        do {
            draft = try await repository.load(listID: listID)
            isLoaded = true
        } catch {
            loadErrorMessage = error.localizedDescription
        }
    }

    private func save() {
        guard canSave else { return }
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                try await repository.save(schema: draft, for: listID)
                onSaved()
                dismiss()
            } catch {
                saveErrorMessage = error.localizedDescription
            }
        }
    }
}
