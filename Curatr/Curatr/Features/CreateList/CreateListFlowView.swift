import SwiftUI

/// The create-List flow: three swipeable pages — Name/description/Rating, Fields, then
/// Visibility — presented as a sheet (a modal that pushes up from the bottom, iOS's default
/// sheet behaviour). The pager fills the full sheet height; the page dots and Back/Next/Create
/// List buttons float above it as an overlay (mirroring the RN reference's absolutely-positioned
/// footer) rather than taking their own layout row, so a tall page (many Fields) always scrolls
/// fully behind them instead of squeezing the pager or clipping content. Each page reserves
/// `CuratrSpacing.floatingControlsClearance` at its own bottom so nothing ends up hidden under
/// the floating bar. Ends in one `SchemaRepository.create` call, made here on the last page — no
/// individual page ever talks to the repository.
struct CreateListFlowView: View {
    let repository: SchemaRepository
    var onSaved: (ListID) -> Void = { _ in }

    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var icon: String?
    @State private var description = ""
    @State private var draft = SchemaDraft()
    @State private var visibility: Visibility = .private
    @State private var currentPage = 0
    @State private var isSaving = false
    @State private var saveErrorMessage: String?

    private let pageCount = 3

    var body: some View {
        VStack(spacing: 0) {
            header
            ZStack(alignment: .bottom) {
                TabView(selection: $currentPage) {
                    NameDetailsPageView(name: $name, icon: $icon, description: $description, draft: $draft)
                        .tag(0)
                    FieldsPageView(draft: $draft)
                        .tag(1)
                    VisibilityPageView(
                        visibility: $visibility,
                        name: trimmedName,
                        fieldCount: draft.fields.count,
                        ratingSummary: ratingSummary
                    )
                    .tag(2)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                floatingControls
            }
        }
        .background(CuratrColor.background)
        .overlay(
            UnevenRoundedRectangle(
                topLeadingRadius: CuratrRadius.large,
                bottomLeadingRadius: 0,
                bottomTrailingRadius: 0,
                topTrailingRadius: CuratrRadius.large
            )
            .stroke(CuratrColor.border, lineWidth: 1)
        )
        .presentationCornerRadius(CuratrRadius.large)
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

    private var header: some View {
        HStack {
            Color.clear.frame(width: 40, height: 40)
            Spacer()
            Text("Create List")
                .font(.muli(20, bold: true))
                .foregroundStyle(CuratrColor.black)
            Spacer()
            closeButton
        }
        .padding(.horizontal, CuratrSpacing.screenHorizontal)
        .padding(.top, CuratrSpacing.large)
        .padding(.bottom, CuratrSpacing.medium)
    }

    private var closeButton: some View {
        Button(action: { dismiss() }) {
            Image(systemName: "xmark")
                .foregroundStyle(CuratrColor.black)
                .frame(width: 40, height: 40)
                .background(CuratrColor.primary)
                .overlay(Circle().stroke(CuratrColor.border, lineWidth: 1))
                .clipShape(Circle())
        }
        .buttonStyle(.curatr)
    }

    /// Floats above the pager rather than living in its layout row, per the RN reference's
    /// absolutely-positioned `fixedStepIndicators` + `bottomActions`.
    private var floatingControls: some View {
        VStack(spacing: CuratrSpacing.medium) {
            pageIndicator
            actionRow
        }
        .padding(.top, CuratrSpacing.medium)
        .padding(.bottom, CuratrSpacing.large)
    }

    private var pageIndicator: some View {
        HStack(spacing: CuratrSpacing.small) {
            ForEach(0..<pageCount, id: \.self) { index in
                Capsule()
                    .fill(index == currentPage ? CuratrColor.primary : CuratrColor.lightGray)
                    .overlay(Capsule().stroke(CuratrColor.border, lineWidth: 1))
                    .frame(width: index == currentPage ? 24 : 10, height: 10)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: currentPage)
    }

    private var isLastPage: Bool { currentPage == pageCount - 1 }

    private var actionRow: some View {
        HStack(spacing: CuratrSpacing.medium) {
            if currentPage > 0 {
                CuratrPillButton(title: "Back", filled: false, fillWidth: true, action: goBack)
            }
            CuratrPillButton(title: actionTitle, fillWidth: true, action: primaryAction)
                .disabled(isLastPage && !canCreate)
                .opacity(isLastPage && !canCreate ? 0.5 : 1)
        }
        .padding(.horizontal, CuratrSpacing.screenHorizontal)
    }

    private var actionTitle: String {
        guard isLastPage else { return "Next" }
        return isSaving ? "Saving…" : "Create List"
    }

    private var canCreate: Bool {
        !trimmedName.isEmpty && draft.validate().isEmpty
    }

    private func primaryAction() {
        guard isLastPage else {
            withAnimation { currentPage += 1 }
            return
        }
        save()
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

    private func save() {
        guard canCreate else { return }
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                let list = NewList(name: trimmedName, description: trimmedDescription, visibility: visibility, icon: icon)
                let listID = try await repository.create(list: list, schema: draft)
                onSaved(listID)
                dismiss()
            } catch {
                saveErrorMessage = error.localizedDescription
            }
        }
    }
}
