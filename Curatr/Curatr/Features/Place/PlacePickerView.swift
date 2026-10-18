import MapKit
import SwiftUI

/// The sheet that picks an Entry's Place: type, pick a suggestion, done. Picking resolves the
/// suggestion to a real place first, so what's stored always has its point (CONTEXT.md, Place).
struct PlacePickerView: View {
    let onPick: (Place) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var search = PlaceSearch()
    @State private var resolving: MKLocalSearchCompletion?
    @State private var didFailToResolve = false
    @FocusState private var isQueryFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            CuratrModalHeader(title: "Choose a Place", onClose: { dismiss() })
            VStack(alignment: .leading, spacing: CuratrSpacing.medium) {
                CuratrTextField(placeholder: "Search for a place or address", text: $search.query)
                    .focused($isQueryFocused)
                    .submitLabel(.search)
                if search.isFailed || didFailToResolve {
                    Text("Couldn't search right now. Check your connection and try again.")
                        .curatrText(.caption, color: CuratrColor.error)
                }
            }
            .padding(.horizontal, CuratrSpacing.screenHorizontal)
            .padding(.vertical, CuratrSpacing.large)
            List(search.suggestions, id: \.self) { suggestion in
                Button {
                    pick(suggestion)
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: CuratrSpacing.xs) {
                            Text(suggestion.title)
                                .curatrText(.rowTitle)
                            if !suggestion.subtitle.isEmpty {
                                Text(suggestion.subtitle)
                                    .curatrText(.secondary)
                            }
                        }
                        Spacer()
                        if resolving == suggestion {
                            ProgressView()
                        }
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(resolving != nil)
                .listRowBackground(CuratrColor.background)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
        }
        .background(CuratrColor.background)
        .onAppear { isQueryFocused = true }
    }

    private func pick(_ suggestion: MKLocalSearchCompletion) {
        resolving = suggestion
        didFailToResolve = false
        Task {
            defer { resolving = nil }
            guard let place = await search.resolve(suggestion) else {
                didFailToResolve = true
                return
            }
            onPick(place)
            dismiss()
        }
    }
}
