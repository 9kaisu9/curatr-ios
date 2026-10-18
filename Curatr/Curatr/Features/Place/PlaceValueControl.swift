import SwiftUI

/// An Entry's Place on the Add Entry and Edit Entry forms: what's picked, with Change and Remove,
/// or a button to pick one. A new pick replaces the whole snapshot (CONTEXT.md, Place).
struct PlaceValueControl: View {
    @Binding var place: Place?

    @State private var isPicking = false

    var body: some View {
        Group {
            if let place {
                CuratrCard {
                    HStack(spacing: CuratrSpacing.medium) {
                        Image(systemName: "mappin.and.ellipse")
                            .foregroundStyle(CuratrColor.black)
                        PlaceTitle(place: place)
                        Spacer(minLength: 0)
                        Button("Change") { isPicking = true }
                            .curatrText(.control)
                            .buttonStyle(.curatr)
                        Button {
                            self.place = nil
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(CuratrColor.gray)
                        }
                        .buttonStyle(.curatr)
                        .accessibilityLabel("Remove Place")
                    }
                }
            } else {
                Button {
                    isPicking = true
                } label: {
                    Label("Choose a Place", systemImage: "mappin.and.ellipse")
                        .curatrText(.control)
                        .padding(.horizontal, CuratrSpacing.large)
                        .frame(minHeight: 44)
                        .background(CuratrColor.white)
                        .curatrPillShape()
                }
                .buttonStyle(.curatr)
            }
        }
        .sheet(isPresented: $isPicking) {
            PlacePickerView(current: place) { place = $0 }
        }
    }
}

/// The Place row on the Add Entry and Edit Entry forms: its label, then the control.
struct PlaceFormRow: View {
    @Binding var place: Place?

    var body: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            FieldLabel(text: "Place")
            PlaceValueControl(place: $place)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A Place's title, and its address under it when the name took the title.
struct PlaceTitle: View {
    let place: Place

    var body: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.xs) {
            Text(place.title)
                .curatrText(.rowTitle)
            if let subtitle = place.subtitle {
                Text(subtitle)
                    .curatrText(.secondary)
            }
        }
    }
}
