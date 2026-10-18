import MapKit
import SwiftUI

/// The sheet that picks an Entry's Place: type, pick a suggestion, done. Picking resolves the
/// suggestion to a real place first, so what's stored always has its point (CONTEXT.md, Place).
/// A spot Apple's places don't have is dropped as a pin instead, via "Pick on map".
struct PlacePickerView: View {
    /// The Place being changed, if any — where "Pick on map" opens.
    let current: Place?
    let onPick: (Place) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var search = PlaceSearch()
    @State private var resolving: MKLocalSearchCompletion?
    @State private var didFailToResolve = false
    @State private var isDroppingPin = false
    @FocusState private var isQueryFocused: Bool

    var body: some View {
        NavigationStack {
            searchContent
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(isPresented: $isDroppingPin) {
                    PinDropView(startingAt: current) { place in
                        onPick(place)
                        dismiss()
                    }
                }
        }
    }

    private var searchContent: some View {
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
                Button {
                    isQueryFocused = false
                    isDroppingPin = true
                } label: {
                    Label("Not listed? Pick it on the map", systemImage: "mappin.and.ellipse")
                        .curatrText(.control)
                }
                .buttonStyle(.curatr)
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
