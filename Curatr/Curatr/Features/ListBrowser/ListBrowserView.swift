import SwiftUI

/// Every List the Account owns, newest first, pushed from home's "Lists ›" — the whole catalogue
/// home only previews, and where searching Lists will live once it exists. Owned Lists only;
/// Watched ones join once Watch exists (#88).
///
/// Loads its own Lists rather than borrowing home's, fetch-on-open like everything else (#6). A
/// List's Entries are reached through the `NavigationStack` `HomeView` owns, which registers that
/// destination.
struct ListBrowserView: View {
    let repository: SchemaRepository

    /// nil until the first load lands, so "still loading" and "no Lists" never look alike.
    @State private var lists: [ListSummary]?
    @State private var loadErrorMessage: String?
    @State private var isCreatingList = false
    @State private var editingList: ListSummary?

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(CuratrColor.background)
            .navigationTitle("Lists")
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NewListButton { isCreatingList = true }
                }
            }
            .task { await load() }
            .sheet(isPresented: $isCreatingList, onDismiss: reload) {
                CreateListFlowView(repository: repository)
            }
            .sheet(item: $editingList, onDismiss: reload) { list in
                EditListFlowView(listID: list.id, repository: repository)
            }
            .alert(
                "Couldn't load your Lists",
                isPresented: Binding(
                    get: { loadErrorMessage != nil && lists != nil },
                    set: { if !$0 { loadErrorMessage = nil } }
                )
            ) {
                Button("OK", role: .cancel) { loadErrorMessage = nil }
            } message: {
                Text(loadErrorMessage ?? "")
            }
    }

    @ViewBuilder
    private var content: some View {
        if let lists {
            if lists.isEmpty {
                NoListsView { isCreatingList = true }
            } else {
                ScrollView {
                    ListGrid(lists: lists) { editingList = $0 }
                        .padding(.horizontal, CuratrSpacing.screenHorizontal)
                        .padding(.vertical, CuratrSpacing.large)
                }
                .refreshable { await load() }
            }
        } else if let loadErrorMessage {
            ListsLoadErrorView(message: loadErrorMessage, onRetry: reload)
        } else {
            ProgressView()
        }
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

/// The round "+" that opens New List, in home's header and the List browser's toolbar alike.
struct NewListButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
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
}

/// What an Account with no Lists sees, wherever Lists would be: a way to make the first one.
struct NoListsView: View {
    let onCreate: () -> Void

    var body: some View {
        VStack(spacing: CuratrSpacing.medium) {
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
            CuratrPillButton(title: "Create Your First List", action: onCreate)
                .padding(.top, CuratrSpacing.small)
        }
        .padding(.horizontal, CuratrSpacing.section)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// A first load that failed, with nothing yet on screen to fall back to — Lists by default.
struct ListsLoadErrorView: View {
    var title = "Couldn't load your Lists"
    let message: String
    let onRetry: () -> Void

    var body: some View {
        VStack(spacing: CuratrSpacing.medium) {
            Text(title)
                .font(.muli(18, bold: true))
                .foregroundStyle(CuratrColor.black)
            Text(message)
                .font(.muli(14))
                .foregroundStyle(CuratrColor.gray)
                .multilineTextAlignment(.center)
            CuratrPillButton(title: "Try Again", action: onRetry)
        }
        .padding(.horizontal, CuratrSpacing.section)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
