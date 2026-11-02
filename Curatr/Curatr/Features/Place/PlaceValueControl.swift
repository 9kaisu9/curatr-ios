import SwiftUI

/// An Entry's Place on the Add Entry and Edit Entry forms: what's picked — tap it to pick again,
/// or × to remove it unless the List requires a Place — or a button to pick one. A new pick
/// replaces the whole snapshot (CONTEXT.md, Place). The same 50pt pill as the Rating box beside
/// it, so the Place shows as one line.
struct PlaceValueControl: View {
    @Binding var place: Place?
    var isRequired = false

    @State private var isPicking = false

    var body: some View {
        Group {
            if let place {
                // A pill the Rating box's height, like every input on the form, so the two sit
                // level: one line, the Place's title (name, else address).
                HStack(spacing: CuratrSpacing.small) {
                    Button {
                        isPicking = true
                    } label: {
                        HStack(spacing: CuratrSpacing.small) {
                            Image(systemName: "mappin.and.ellipse")
                                .foregroundStyle(CuratrColor.text)
                            Text(place.title)
                                .curatrText(.body)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.curatr)
                    .accessibilityHint("Choose a different Place")
                    if !isRequired {
                        Button {
                            self.place = nil
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(CuratrColor.secondaryText)
                        }
                        .buttonStyle(.curatr)
                        .accessibilityLabel("Remove Place")
                    }
                }
                .padding(.horizontal, 12)
                .frame(minHeight: 50)
                .background(CuratrColor.surface)
                .curatrPillShape()
            } else {
                Button {
                    isPicking = true
                } label: {
                    Label("Choose a Place", systemImage: "mappin.and.ellipse")
                        .curatrText(.control)
                        .padding(.horizontal, CuratrSpacing.large)
                        // The Rating box's height, so the two sit level when they share a row.
                        .frame(maxWidth: .infinity, minHeight: 50)
                        .background(CuratrColor.surface)
                        .curatrPillShape()
                }
                .buttonStyle(.curatr)
            }
        }
        .curatrSheet(isPresented: $isPicking) {
            PlacePickerView(current: place) { place = $0 }
        }
    }
}

/// The Place row on the Add Entry and Edit Entry forms: its label, then the control. A Place Voice
/// Entry proposed carries the label's mic until it's changed or cleared.
struct PlaceFormRow: View {
    @Binding var place: Place?
    var isRequired = false
    var isVoiceFilled = false

    var body: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            FieldLabel(text: "Place", isRequired: isRequired, isVoiceFilled: isVoiceFilled)
            PlaceValueControl(place: $place, isRequired: isRequired)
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
