import SwiftUI

/// The Schema builder reached from creating a brand-new List, after `NewListView` has collected
/// the List's Name and description. Starts on a blank prompt; adding a Field expands it in
/// place. The Rating section sits below the Field list always, since Rating is available whether
/// or not the List has any Fields yet. A thin renderer over `SchemaDraft` — every rule it
/// enforces (blank names block save, deleting a Field removes it outright) lives on the draft
/// itself.
struct NewSchemaBuilderView: View {
    let list: NewList
    let repository: SchemaRepository
    var onSaved: (ListID) -> Void = { _ in }

    @State private var draft = SchemaDraft()
    @State private var expandedFieldID: FieldDraft.ID?
    @State private var fieldPendingDeletion: FieldDraft?
    @State private var isSaving = false
    @State private var saveErrorMessage: String?

    var body: some View {
        ScrollView {
            VStack(spacing: CuratrSpacing.large) {
                if hasFields {
                    fieldList
                } else {
                    blankPrompt
                }
                RatingSectionView(draft: $draft)
                if hasFields {
                    saveButton
                }
            }
            .padding(.horizontal, CuratrSpacing.screenHorizontal)
            .padding(.vertical, CuratrSpacing.section)
        }
        .background(CuratrColor.background)
        .confirmationDialog(
            deleteConfirmationTitle,
            isPresented: isDeleteConfirmationPresented,
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) {
                if let field = fieldPendingDeletion {
                    draft.deleteField(field.id)
                }
                fieldPendingDeletion = nil
            }
            Button("Cancel", role: .cancel) {
                fieldPendingDeletion = nil
            }
        }
        .alert(
            "Couldn't save",
            isPresented: Binding(
                get: { saveErrorMessage != nil },
                set: { if !$0 { saveErrorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) { saveErrorMessage = nil }
        } message: {
            Text(saveErrorMessage ?? "")
        }
    }

    private var hasFields: Bool { !draft.fields.isEmpty }

    private var blankPrompt: some View {
        VStack(spacing: CuratrSpacing.large) {
            Text("What do you want to track?")
                .font(.muli(20, bold: true))
                .foregroundStyle(CuratrColor.black)
                .multilineTextAlignment(.center)
            Text("Every List starts with Name, a photo, and a Rating for free.")
                .font(.muli(14))
                .foregroundStyle(CuratrColor.gray)
                .multilineTextAlignment(.center)
            CuratrPillButton(title: "Add your first Field", action: addField)
        }
    }

    private var fieldList: some View {
        VStack(spacing: CuratrSpacing.medium) {
            ForEach(draft.fields) { field in
                FieldCardView(
                    field: binding(for: field),
                    isExpanded: expandedFieldID == field.id,
                    onToggleExpanded: { toggleExpanded(field.id) },
                    onDeleteRequested: { fieldPendingDeletion = field }
                )
            }
        }
    }

    private var saveButton: some View {
        CuratrPillButton(title: isSaving ? "Saving…" : "Save", action: save)
    }

    private var deleteConfirmationTitle: String {
        guard let field = fieldPendingDeletion else { return "" }
        return "Delete \(field.displayName)?"
    }

    private var isDeleteConfirmationPresented: Binding<Bool> {
        Binding(
            get: { fieldPendingDeletion != nil },
            set: { if !$0 { fieldPendingDeletion = nil } }
        )
    }

    private func binding(for field: FieldDraft) -> Binding<FieldDraft> {
        Binding(
            get: { field },
            set: { draft.updateField($0) }
        )
    }

    private func addField() {
        let id = draft.addField(type: .text)
        expandedFieldID = id
    }

    private func toggleExpanded(_ id: FieldDraft.ID) {
        expandedFieldID = (expandedFieldID == id) ? nil : id
    }

    private func save() {
        guard draft.validate().isEmpty else { return }
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                let listID = try await repository.create(list: list, schema: draft)
                onSaved(listID)
            } catch {
                saveErrorMessage = error.localizedDescription
            }
        }
    }
}
