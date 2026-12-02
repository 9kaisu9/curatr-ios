import SwiftUI

/// A List's card colour in Create and Edit List, under its Name: a swatch of what it draws as, and
/// its name. Tapping it opens `ListColorSheet` from the bottom.
struct ListColorField: View {
    let title: String
    @Binding var selection: ListColor

    @State private var isPickerPresented = false

    /// "Default" for a List left on white, otherwise the colour's own name.
    private var name: String {
        selection == .defaultCard ? "Default" : selection.accessibilityName
    }

    var body: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            Text(title)
                .curatrText(.rowTitle)
            Button {
                isPickerPresented = true
            } label: {
                HStack(spacing: CuratrSpacing.small) {
                    ListColorSwatch(color: selection.drawn, diameter: 28)
                    Text(name)
                        .curatrText(.body)
                    Spacer(minLength: 0)
                }
                .curatrFieldPill()
            }
            .buttonStyle(.curatr)
            .accessibilityLabel("\(title), \(name)")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .curatrSheet(isPresented: $isPickerPresented, detents: [.medium]) {
            ListColorSheet(title: title, selection: $selection)
        }
    }
}

/// Picks a List's card colour from the presets, marking the one it draws as. It takes effect at once;
/// there's nothing to confirm. A List's own hex, from when those could be typed, marks none.
struct ListColorSheet: View {
    let title: String
    @Binding var selection: ListColor

    @Environment(\.dismiss) private var dismiss

    private let columns = Array(repeating: GridItem(.flexible(), spacing: CuratrSpacing.medium), count: 5)

    var body: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.large) {
            CuratrModalHeader(title: title, onClose: { dismiss() })
            LazyVGrid(columns: columns, spacing: CuratrSpacing.medium) {
                ForEach(ListColor.presets, id: \.name) { preset in
                    let isSelected = selection.drawn == preset.color
                    Button {
                        // Tapping the one it already draws as changes nothing, what's stored included.
                        if !isSelected { selection = preset.color }
                    } label: {
                        ListColorSwatch(color: preset.color, diameter: 44, isSelected: isSelected)
                            // A button here, so pressable (`CuratrElevation`); the swatch alone is a dot.
                            .curatrElevation(.pressable)
                    }
                    .buttonStyle(.curatr)
                    .accessibilityLabel(preset.name.capitalized)
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            .padding(.horizontal, CuratrSpacing.screenHorizontal)
            Spacer(minLength: 0)
        }
        .padding(.top, CuratrSpacing.medium)
        .background(CuratrColor.background)
    }
}

/// A colour as a bordered circle; selected, its border thickens.
struct ListColorSwatch: View {
    let color: ListColor
    var diameter: CGFloat
    var isSelected = false

    var body: some View {
        // A dot of the colour whatever the look: it shows the colour, it isn't a control's shape.
        Circle()
            .fill(color.color)
            .frame(width: diameter, height: diameter)
            .curatrBorder(literal: Circle(), weight: isSelected ? .selected : .regular)
    }
}
