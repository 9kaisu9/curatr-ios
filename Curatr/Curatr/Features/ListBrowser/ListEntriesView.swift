import SwiftUI

/// Where a List opens, from home or the List browser. A stub until the Entry list itself lands (#84): it shows
/// which List this is and offers Add Entry, so adding one stays reachable now that home has
/// replaced the placeholder root that used to offer it.
///
/// The Schema is loaded fresh on each Add Entry tap rather than once on open, so an Edit List made
/// in between is never answered with a stale form (#37's fetch-on-open rule).
struct ListEntriesView<AddEntryContent: View>: View {
    let list: ListSummary
    let repository: SchemaRepository
    @ViewBuilder let addEntry: (SchemaDraft) -> AddEntryContent

    @State private var addEntrySchema: SchemaDraft?
    @State private var isLoadingSchema = false
    @State private var loadErrorMessage: String?

    var body: some View {
        VStack(spacing: CuratrSpacing.medium) {
            ListIconView(icon: list.details.icon, symbolSize: 32)
                .frame(width: 80, height: 80)
                .overlay(Circle().stroke(CuratrColor.border, lineWidth: 1))
                .clipShape(Circle())
            Text(list.details.name)
                .font(.muli(22, bold: true))
                .foregroundStyle(CuratrColor.black)
                .multilineTextAlignment(.center)
            if !list.details.description.isEmpty {
                Text(list.details.description)
                    .font(.muli(14))
                    .foregroundStyle(CuratrColor.gray)
                    .multilineTextAlignment(.center)
            }
            Text("Your Entries will show here.")
                .font(.muli(14))
                .foregroundStyle(CuratrColor.gray)
                .padding(.top, CuratrSpacing.large)
            CuratrPillButton(title: isLoadingSchema ? "Loading…" : "Add Entry", action: startAddEntry)
                .disabled(isLoadingSchema)
        }
        .padding(.horizontal, CuratrSpacing.section)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(CuratrColor.background)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(
            isPresented: Binding(
                get: { addEntrySchema != nil },
                set: { if !$0 { addEntrySchema = nil } }
            )
        ) {
            if let addEntrySchema {
                addEntry(addEntrySchema)
            }
        }
        .alert(
            "Couldn't open this List",
            isPresented: Binding(
                get: { loadErrorMessage != nil },
                set: { if !$0 { loadErrorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) { loadErrorMessage = nil }
        } message: {
            Text(loadErrorMessage ?? "")
        }
    }

    private func startAddEntry() {
        isLoadingSchema = true
        Task {
            defer { isLoadingSchema = false }
            do {
                addEntrySchema = try await repository.load(listID: list.id)
            } catch {
                loadErrorMessage = error.localizedDescription
            }
        }
    }
}
