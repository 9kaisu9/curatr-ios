import SwiftUI

/// Where a List opens, from home or the List browser: every Entry it holds that hasn't been
/// deleted, newest first — each with its Main Photo, Name and Rating — and Add Entry. Tapping an
/// Entry pushes its own screen, where it is viewed, edited and deleted.
///
/// Fetch-on-open, no live sync (#6, #37): the Schema and the Entries load together whenever this
/// screen appears — including on returning from an Entry — and again after Add Entry closes or an
/// Entry is saved or deleted. So a Schema change made elsewhere shows on the next open: a renamed
/// Field reads under its new name, a deleted Field's values are gone, and a Single-Select widened to
/// Multi-Select reads as one.
struct ListEntriesView<AddEntryContent: View>: View {
    let list: ListSummary
    let repository: SchemaRepository
    let entryRepository: EntryRepository
    @ViewBuilder let addEntry: (SchemaDraft) -> AddEntryContent

    /// nil until the first load lands, so "still loading" and "no Entries" never look alike.
    @State private var loaded: Loaded?
    @State private var loadErrorMessage: String?
    @State private var isAddingEntry = false
    @State private var openedEntry: Entry?

    private struct Loaded {
        let schema: SchemaDraft
        let entries: [Entry]
    }

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(CuratrColor.background)
            .navigationTitle(list.details.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { isAddingEntry = true } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("Add Entry")
                    .disabled(loaded == nil)
                }
            }
            .task { await load() }
            .sheet(isPresented: $isAddingEntry, onDismiss: reload) {
                if let loaded {
                    addEntry(loaded.schema)
                }
            }
            .navigationDestination(item: $openedEntry) { entry in
                if let loaded {
                    EntryDetailView(entry: entry, schema: loaded.schema, entryRepository: entryRepository, onChanged: reload)
                }
            }
            .alert(
                "Couldn't load this List",
                isPresented: Binding(
                    // The full-screen error below covers a first load that failed; this alert is for
                    // a reload failing over Entries already on screen, which stay put.
                    get: { loadErrorMessage != nil && loaded != nil },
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
        if let loaded {
            ScrollView {
                VStack(spacing: CuratrSpacing.medium) {
                    header
                    if loaded.entries.isEmpty {
                        noEntries
                    } else {
                        ForEach(loaded.entries) { entry in
                            Button { openedEntry = entry } label: {
                                EntryRow(entry: entry, showsRating: loaded.schema.ratingEnabled)
                            }
                            .buttonStyle(.curatr)
                        }
                    }
                }
                .padding(.horizontal, CuratrSpacing.screenHorizontal)
                .padding(.vertical, CuratrSpacing.large)
            }
            .refreshable { await load() }
        } else if let loadErrorMessage {
            VStack(spacing: CuratrSpacing.medium) {
                Text("Couldn't load this List")
                    .font(.muli(18, bold: true))
                    .foregroundStyle(CuratrColor.black)
                Text(loadErrorMessage)
                    .font(.muli(14))
                    .foregroundStyle(CuratrColor.gray)
                    .multilineTextAlignment(.center)
                CuratrPillButton(title: "Try Again", action: reload)
            }
            .padding(.horizontal, CuratrSpacing.section)
        } else {
            ProgressView()
        }
    }

    private var header: some View {
        VStack(spacing: CuratrSpacing.small) {
            ListIconView(icon: list.details.icon, symbolSize: 32)
                .frame(width: 80, height: 80)
                .overlay(Circle().stroke(CuratrColor.border, lineWidth: 1))
                .clipShape(Circle())
            if !list.details.description.isEmpty {
                Text(list.details.description)
                    .font(.muli(14))
                    .foregroundStyle(CuratrColor.gray)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.bottom, CuratrSpacing.medium)
    }

    private var noEntries: some View {
        VStack(spacing: CuratrSpacing.medium) {
            Text("No Entries yet")
                .font(.muli(18, bold: true))
                .foregroundStyle(CuratrColor.black)
            CuratrPillButton(title: "Add Entry") { isAddingEntry = true }
        }
        .padding(.top, CuratrSpacing.large)
    }

    private func reload() {
        Task { await load() }
    }

    private func load() async {
        do {
            async let schema = repository.load(listID: list.id)
            async let entries = entryRepository.load(listID: list.id)
            loaded = try await Loaded(schema: schema, entries: entries)
            loadErrorMessage = nil
        } catch {
            loadErrorMessage = error.localizedDescription
        }
    }
}

/// One Entry in a List's Entry list: Main Photo, Name, and its Rating when the List uses Ratings.
struct EntryRow: View {
    let entry: Entry
    let showsRating: Bool

    var body: some View {
        HStack(spacing: CuratrSpacing.medium) {
            MainPhotoThumbnail()
            Text(entry.name)
                .font(.muli(16, bold: true))
                .foregroundStyle(CuratrColor.black)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            if showsRating {
                RatingBadge(rating: entry.rating)
            }
        }
        .contentShape(Rectangle())
    }
}
