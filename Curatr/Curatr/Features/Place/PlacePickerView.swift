import MapKit
import SwiftUI

/// The sheet that picks an Entry's Place: type, pick a suggestion, done. Picking resolves the
/// suggestion to a real place first, so what's stored always has its point (CONTEXT.md, Place).
/// A spot Apple's places don't have is dropped as a pin instead, via "Pick on map".
///
/// Where the phone is helps if Curatr may see it (#135): the first open asks, and with access the
/// picker lists what's near before anything is typed, favours nearby results, and offers "Use this
/// spot" — a pin dropped where you stand, nameable like any other. Without access everything else
/// works the same, just without "near you".
struct PlacePickerView: View {
    /// The Place being changed, if any — where "Pick on map" opens.
    let current: Place?
    let onPick: (Place) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.isOnPublicList) private var isOnPublicList
    @State private var search = PlaceSearch()
    @State private var resolving: MKLocalSearchCompletion?
    @State private var didFailToResolve = false
    @State private var isDroppingPin = false
    /// Where the pin screen opens: the current Place for "Not listed?", where you stand for "Use
    /// this spot".
    @State private var pinStartsAt: Place?
    @State private var location = PhoneLocation()
    @State private var nearby: [Place] = []
    @State private var hasAppeared = false
    @FocusState private var isQueryFocused: Bool

    var body: some View {
        NavigationStack {
            searchContent
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(isPresented: $isDroppingPin) {
                    PinDropView(startingAt: pinStartsAt) { place in
                        onPick(place)
                        dismiss()
                    }
                }
        }
    }

    /// Said the moment a Place is picked for a Public List — "Use this spot" above all, the way a
    /// home address ends up public (Children's code standards 4 and 10; #194).
    static let publicListNotice = "This List is Public: everyone who can see it will see this Place."

    private var searchContent: some View {
        VStack(spacing: 0) {
            CuratrModalHeader(title: "Choose a Place", onClose: { dismiss() })
            VStack(alignment: .leading, spacing: CuratrSpacing.medium) {
                CuratrTextField(placeholder: "Search for a place or address", text: $search.query)
                    .focused($isQueryFocused)
                    .submitLabel(.search)
                if isOnPublicList {
                    Text(Self.publicListNotice)
                        .curatrText(.caption)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if search.isFailed || didFailToResolve {
                    Text("Couldn't search right now. Check your connection and try again.")
                        .curatrText(.caption, color: CuratrColor.error)
                }
                Button {
                    dropPin(at: current)
                } label: {
                    Label("Not listed? Pick it on the map", systemImage: "mappin.and.ellipse")
                        .curatrText(.control)
                }
                .buttonStyle(.curatr)
            }
            .padding(.horizontal, CuratrSpacing.screenHorizontal)
            .padding(.vertical, CuratrSpacing.large)
            if search.query.isEmpty {
                nearYou
            } else {
                suggestions
            }
        }
        .background(CuratrColor.background)
        .onAppear {
            // Once per picker, not again on coming back from the pin screen: otherwise a second
            // reading reorders what's nearby under the user's thumb.
            guard !hasAppeared else { return }
            hasAppeared = true
            location.start()
            // With location off there's nothing to show until something is typed, so start there;
            // otherwise leave the keyboard down so what's nearby can be seen.
            isQueryFocused = location.access == .refused
        }
        .onChange(of: location.access) { _, access in
            // Refused just now, at the prompt: same reasoning as on appearing.
            if access == .refused {
                isQueryFocused = true
            }
        }
        .task(id: location.fixCount) {
            guard let coordinate = location.coordinate else { return }
            search.favour(coordinate)
            nearby = await search.nearby(coordinate)
        }
    }

    /// Before anything is typed: "Use this spot" and Apple's places near you, or — with location
    /// off — a word on why there are none, and the way to turn it on.
    @ViewBuilder
    private var nearYou: some View {
        switch location.access {
        case .allowed:
            List {
                if let coordinate = location.coordinate {
                    Button {
                        dropPin(at: Place(pinnedAt: coordinate, name: "", address: nil))
                    } label: {
                        Label("Use this spot", systemImage: "location.fill")
                            .curatrText(.rowTitle)
                    }
                    .buttonStyle(.plain)
                    .listRowBackground(CuratrColor.background)
                } else if location.didFail {
                    Text("Couldn't find where you are. Search or pick on the map instead.")
                        .curatrText(.secondary)
                        .listRowBackground(CuratrColor.background)
                } else {
                    HStack(spacing: CuratrSpacing.small) {
                        ProgressView()
                        Text("Finding where you are…")
                            .curatrText(.secondary)
                    }
                    .listRowBackground(CuratrColor.background)
                }
                if !nearby.isEmpty {
                    Section {
                        ForEach(nearby, id: \.self) { place in
                            Button {
                                onPick(place)
                                dismiss()
                            } label: {
                                PlaceTitle(place: place)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .listRowBackground(CuratrColor.background)
                        }
                    } header: {
                        Text("Near you")
                            .curatrText(.rowTitle)
                    }
                }
            }
            .curatrScrollEdgeLine()
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
        case .refused:
            VStack(alignment: .leading, spacing: CuratrSpacing.small) {
                Text("Location is off for Curatr, so places near you can't be listed. Search or pick on the map instead.")
                    .curatrText(.secondary)
                OpenSettingsButton()
            }
            .padding(.horizontal, CuratrSpacing.screenHorizontal)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        case .undecided:
            Spacer()
        }
    }

    private var suggestions: some View {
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
        .curatrScrollEdgeLine()
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }

    private func dropPin(at place: Place?) {
        isQueryFocused = false
        pinStartsAt = place
        isDroppingPin = true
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

extension EnvironmentValues {
    /// Whether the Entry being added or edited belongs to a Public List, so the Place picker can say
    /// who will see the Place. Set by the List's screen; false anywhere else.
    @Entry var isOnPublicList = false
}
