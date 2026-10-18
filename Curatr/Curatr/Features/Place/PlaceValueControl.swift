import SwiftUI

/// An Entry's Place on the Add Entry and Edit Entry forms: what's picked — tap it to pick again,
/// or × to remove it — or a button to pick one. A new pick replaces the whole snapshot (CONTEXT.md,
/// Place). Sized to share a row with the Rating, so the Place's lines are cut to one each.
struct PlaceValueControl: View {
    @Binding var place: Place?

    @State private var isPicking = false

    var body: some View {
        Group {
            if let place {
                CuratrCard {
                    HStack(spacing: CuratrSpacing.small) {
                        Button {
                            isPicking = true
                        } label: {
                            HStack(spacing: CuratrSpacing.small) {
                                Image(systemName: "mappin.and.ellipse")
                                    .foregroundStyle(CuratrColor.black)
                                PlaceTitle(place: place)
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.curatr)
                        .accessibilityHint("Choose a different Place")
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
                        // The Rating box's height, so the two sit level when they share a row.
                        .frame(maxWidth: .infinity, minHeight: 50)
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
