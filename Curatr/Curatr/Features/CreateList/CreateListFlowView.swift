import SwiftUI

/// The create-List flow: three swipeable pages — Name/description/Rating, Fields, then
/// Visibility — presented as a sheet (a modal that pushes up from the bottom, iOS's default
/// sheet behaviour). Per the RN reference, only the page-dot indicator is a shared, fixed
/// overlay; each page carries its own `CreateListPageActions` (Back/Next/Create List) so that
/// row swipes with the page instead of staying put while content moves underneath it. Each page
/// reserves `CuratrSpacing.floatingControlsClearance` at its own bottom so nothing ends up
/// hidden under its own floating row. Ends in one `SchemaRepository.create` call, made here on
/// the last page — no individual page ever talks to the repository.
struct CreateListFlowView: View {
    let repository: SchemaRepository
    var onSaved: (ListID) -> Void = { _ in }

    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var icon: ListIcon?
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
                    NameDetailsPageView(
                        name: $name,
                        icon: $icon,
                        description: $description,
                        draft: $draft,
                        onNext: goNext
                    )
                    .tag(0)
                    FieldsPageView(draft: $draft, onBack: goBack, onNext: goNext)
                        .tag(1)
                    VisibilityPageView(
                        visibility: $visibility,
                        name: trimmedName,
                        fieldCount: draft.fields.count,
                        ratingSummary: ratingSummary,
                        onBack: goBack,
                        onCreate: save,
                        isSaving: isSaving,
                        canCreate: canCreate
                    )
                    .tag(2)
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                pageIndicator
                    .padding(.bottom, CreateListPageActions.height + CuratrSpacing.small)
            }
        }
        .background(CuratrColor.background)
        .overlay(TopRoundedBorder(radius: CuratrRadius.large).stroke(CuratrColor.border, lineWidth: 1))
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
        VStack(spacing: CuratrSpacing.medium) {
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
            Rectangle()
                .fill(CuratrColor.border)
                .frame(height: 1)
        }
        .padding(.top, CuratrSpacing.large)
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

/// A rounded-rectangle outline missing its bottom edge — used for the modal's border, which
/// shouldn't draw a line across the sheet's bottom (it doesn't separate anything; the sheet ends
/// there).
private struct TopRoundedBorder: Shape {
    var radius: CGFloat

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + radius))
        path.addArc(
            center: CGPoint(x: rect.minX + radius, y: rect.minY + radius),
            radius: radius,
            startAngle: .degrees(180),
            endAngle: .degrees(270),
            clockwise: false
        )
        path.addLine(to: CGPoint(x: rect.maxX - radius, y: rect.minY))
        path.addArc(
            center: CGPoint(x: rect.maxX - radius, y: rect.minY + radius),
            radius: radius,
            startAngle: .degrees(270),
            endAngle: .degrees(0),
            clockwise: false
        )
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        return path
    }
}
