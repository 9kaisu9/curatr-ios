import SwiftUI

/// The create-List flow: three swipeable pages — Name/description/Rating, Fields, then
/// Visibility — presented as a sheet (a modal that pushes up from the bottom, iOS's default
/// sheet behaviour). Swiping and the bottom pill button both drive the same `currentPage`; the
/// dots below the pager track which page you're on. Ends in one `SchemaRepository.create` call,
/// made here on the last page — no individual page ever talks to the repository.
struct CreateListFlowView: View {
    let repository: SchemaRepository
    var onSaved: (ListID) -> Void = { _ in }

    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var description = ""
    @State private var draft = SchemaDraft()
    @State private var visibility: Visibility = .private
    @State private var currentPage = 0
    @State private var isSaving = false
    @State private var saveErrorMessage: String?

    private let pageCount = 3

    var body: some View {
        VStack(spacing: CuratrSpacing.large) {
            closeButtonRow
            TabView(selection: $currentPage) {
                NameDetailsPageView(name: $name, description: $description, draft: $draft)
                    .tag(0)
                FieldsPageView(draft: $draft)
                    .tag(1)
                VisibilityPageView(visibility: $visibility)
                    .tag(2)
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            pageIndicator
            CuratrPillButton(title: actionTitle, action: primaryAction)
                .padding(.horizontal, CuratrSpacing.screenHorizontal)
        }
        .padding(.top, CuratrSpacing.small)
        .padding(.bottom, CuratrSpacing.section)
        .background(CuratrColor.background)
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

    private var closeButtonRow: some View {
        HStack {
            Spacer()
            Button(action: { dismiss() }) {
                Image(systemName: "xmark")
                    .foregroundStyle(CuratrColor.gray)
            }
            .buttonStyle(.curatr)
        }
        .padding(.horizontal, CuratrSpacing.screenHorizontal)
    }

    private var pageIndicator: some View {
        HStack(spacing: CuratrSpacing.small) {
            ForEach(0..<pageCount, id: \.self) { index in
                Circle()
                    .fill(index == currentPage ? CuratrColor.black : CuratrColor.lightGray)
                    .frame(width: 8, height: 8)
            }
        }
    }

    private var actionTitle: String {
        guard currentPage == pageCount - 1 else { return "Next" }
        return isSaving ? "Saving…" : "Create List"
    }

    private func primaryAction() {
        guard currentPage == pageCount - 1 else {
            withAnimation { currentPage += 1 }
            return
        }
        save()
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var trimmedDescription: String {
        description.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func save() {
        guard !trimmedName.isEmpty, draft.validate().isEmpty else { return }
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                let list = NewList(name: trimmedName, description: trimmedDescription, visibility: visibility)
                let listID = try await repository.create(list: list, schema: draft)
                onSaved(listID)
                dismiss()
            } catch {
                saveErrorMessage = error.localizedDescription
            }
        }
    }
}
