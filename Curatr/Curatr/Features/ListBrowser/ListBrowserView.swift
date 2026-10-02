import SwiftUI

/// The app's root once signed in: every List the Account owns, newest first, each opening into
/// its Entries, with New List and Edit List presented from here as the bottom-sheet modals they're
/// designed to be.
///
/// Fetch-on-open, no live sync (#6): Lists load whenever this screen appears — including on
/// returning from a List — and again after a create/edit sheet closes, so a List just made or
/// renamed is there without a pull-to-refresh. Owned Lists only; Watched ones join once Watch
/// exists (#88).
///
/// What a List opens into is `entriesDestination`'s business, not this view's, so the browser
/// needs only the `SchemaRepository` it lists through.
struct ListBrowserView<EntriesDestination: View>: View {
    let repository: SchemaRepository
    @ViewBuilder let entriesDestination: (ListSummary) -> EntriesDestination

    /// nil until the first load lands, so "still loading" and "no Lists" never look alike.
    @State private var lists: [ListSummary]?
    @State private var loadErrorMessage: String?
    @State private var isCreatingList = false
    @State private var editingList: ListSummary?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                header
                content
            }
            .background(CuratrColor.background)
            .toolbar(.hidden, for: .navigationBar)
            .task { await load() }
            .navigationDestination(for: ListID.self) { listID in
                if let list = lists?.first(where: { $0.id == listID }) {
                    entriesDestination(list)
                } else {
                    // A reload dropped this List while it was open — say so rather than go blank.
                    Text("This List is no longer available.")
                        .font(.muli(14))
                        .foregroundStyle(CuratrColor.gray)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(CuratrColor.background)
                }
            }
        }
        .sheet(isPresented: $isCreatingList, onDismiss: reload) {
            CreateListFlowView(repository: repository)
        }
        .sheet(item: $editingList, onDismiss: reload) { list in
            EditListFlowView(listID: list.id, repository: repository)
        }
        .alert(
            "Couldn't load your Lists",
            isPresented: Binding(
                // The full-screen error below covers a first load that failed; this alert is for a
                // reload failing over Lists already on screen, which stay put.
                get: { loadErrorMessage != nil && lists != nil },
                set: { if !$0 { loadErrorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) { loadErrorMessage = nil }
        } message: {
            Text(loadErrorMessage ?? "")
        }
    }

    private var header: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Lists")
                    .font(.muli(28, bold: true))
                    .foregroundStyle(CuratrColor.black)
                Spacer()
                #if DEBUG
                BackendBadgeView()
                #endif
                Button {
                    isCreatingList = true
                } label: {
                    Image(systemName: "plus")
                        .foregroundStyle(CuratrColor.black)
                        .frame(width: 40, height: 40)
                        .background(CuratrColor.primary)
                        .overlay(Circle().stroke(CuratrColor.border, lineWidth: 1))
                        .clipShape(Circle())
                }
                .buttonStyle(.curatr)
                .accessibilityLabel("New List")
            }
            .padding(.horizontal, CuratrSpacing.screenHorizontal)
            .padding(.top, CuratrSpacing.large)
            .padding(.bottom, CuratrSpacing.medium)
            Rectangle()
                .fill(CuratrColor.border)
                .frame(height: 1)
        }
    }

    @ViewBuilder
    private var content: some View {
        if let lists {
            if lists.isEmpty {
                emptyState
            } else {
                ScrollView {
                    LazyVStack(spacing: CuratrSpacing.medium) {
                        ForEach(lists) { list in
                            ListBrowserRow(list: list, onEdit: { editingList = list })
                        }
                    }
                    .padding(.horizontal, CuratrSpacing.screenHorizontal)
                    .padding(.vertical, CuratrSpacing.large)
                }
                .refreshable { await load() }
            }
        } else if let loadErrorMessage {
            centered {
                Text("Couldn't load your Lists")
                    .font(.muli(18, bold: true))
                    .foregroundStyle(CuratrColor.black)
                Text(loadErrorMessage)
                    .font(.muli(14))
                    .foregroundStyle(CuratrColor.gray)
                    .multilineTextAlignment(.center)
                CuratrPillButton(title: "Try Again", action: reload)
            }
        } else {
            centered { ProgressView() }
        }
    }

    private var emptyState: some View {
        centered {
            Image(systemName: "list.bullet.rectangle")
                .font(.system(size: 44))
                .foregroundStyle(CuratrColor.gray)
            Text("No Lists yet")
                .font(.muli(18, bold: true))
                .foregroundStyle(CuratrColor.black)
            Text("A List holds everything you rate — restaurants, coffee, books. Start with one.")
                .font(.muli(14))
                .foregroundStyle(CuratrColor.gray)
                .multilineTextAlignment(.center)
            CuratrPillButton(title: "Create Your First List", action: { isCreatingList = true })
                .padding(.top, CuratrSpacing.small)
        }
    }

    private func centered<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: CuratrSpacing.medium) {
            content()
        }
        .padding(.horizontal, CuratrSpacing.section)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func reload() {
        Task { await load() }
    }

    private func load() async {
        do {
            lists = try await repository.loadOwnedLists()
            loadErrorMessage = nil
        } catch {
            loadErrorMessage = error.localizedDescription
        }
    }
}

/// One List in the browser: tapping the row opens its Entries, and the pencil beside it opens Edit
/// List. The two are siblings rather than one nested in the other, so a tap on the pencil can never
/// also count as a tap on the row.
private struct ListBrowserRow: View {
    let list: ListSummary
    let onEdit: () -> Void

    var body: some View {
        CuratrCard {
            HStack(spacing: CuratrSpacing.medium) {
                NavigationLink(value: list.id) {
                    HStack(spacing: CuratrSpacing.medium) {
                        ListIconView(icon: list.details.icon)
                            .frame(width: 50, height: 50)
                            .overlay(Circle().stroke(CuratrColor.border, lineWidth: 1))
                            .clipShape(Circle())
                        VStack(alignment: .leading, spacing: CuratrSpacing.xs) {
                            Text(list.details.name)
                                .font(.muli(16, bold: true))
                                .foregroundStyle(CuratrColor.black)
                                .lineLimit(1)
                            if !list.details.description.isEmpty {
                                Text(list.details.description)
                                    .font(.muli(13))
                                    .foregroundStyle(CuratrColor.gray)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                            }
                            if list.details.visibility == .public {
                                Text("Public")
                                    .font(.muli(11, bold: true))
                                    .foregroundStyle(CuratrColor.black)
                                    .padding(.horizontal, CuratrSpacing.small)
                                    .padding(.vertical, 2)
                                    .background(CuratrColor.primary)
                                    .curatrPillShape()
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.curatr)
                Button(action: onEdit) {
                    Image(systemName: "pencil")
                        .foregroundStyle(CuratrColor.black)
                        .frame(width: 36, height: 36)
                        .background(CuratrColor.primary)
                        .overlay(Circle().stroke(CuratrColor.border, lineWidth: 1))
                        .clipShape(Circle())
                }
                .buttonStyle(.curatr)
                .accessibilityLabel("Edit \(list.details.name)")
            }
        }
    }
}
