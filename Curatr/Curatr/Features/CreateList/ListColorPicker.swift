import SwiftUI

/// A List's colours in Create and Edit List, under its Name: its card colour, then its second
/// colour, each a swatch of what it draws as and its name. Tapping either opens `ListColorSheet`
/// from the bottom, which picks both.
struct ListColorFields: View {
    @Binding var card: ListColor
    @Binding var second: ListColor?

    @State private var isPickerPresented = false

    var body: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.large) {
            field("Card Color", swatch: card.drawn, name: card == .defaultCard ? "Default" : card.displayName)
            field("Second Color", swatch: second?.drawn, name: second?.displayName ?? "Automatic")
        }
        .curatrSheet(isPresented: $isPickerPresented, detents: [.medium, .large]) {
            ListColorSheet(card: $card, second: $second)
        }
    }

    /// `swatch` nil shows automatic: no colour of its own.
    private func field(_ title: String, swatch: ListColor?, name: String) -> some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            Text(title)
                .curatrText(.rowTitle)
            Button {
                isPickerPresented = true
            } label: {
                HStack(spacing: CuratrSpacing.small) {
                    if let swatch {
                        ListColorSwatch(color: swatch, diameter: 28)
                    } else {
                        ListAutomaticSwatch(diameter: 28)
                    }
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
    }
}

/// Picks a List's card colour from the presets, then its second colour from Automatic and every
/// preset but the card's (`ListPalette.secondColors(for:)`), marking the ones it draws as. Each takes
/// effect at once; there's nothing to confirm. A List's own hex, from when those could be typed, marks
/// none. Picking the second colour as the card puts the second colour back to Automatic.
struct ListColorSheet: View {
    @Binding var card: ListColor
    @Binding var second: ListColor?

    @Environment(\.dismiss) private var dismiss

    private let columns = Array(repeating: GridItem(.flexible(), spacing: CuratrSpacing.medium), count: 5)

    var body: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.large) {
            CuratrModalHeader(title: "Colors", onClose: { dismiss() })
            ScrollView {
                VStack(alignment: .leading, spacing: CuratrSpacing.large) {
                    Text("Card Color")
                        .curatrText(.rowTitle)
                    LazyVGrid(columns: columns, spacing: CuratrSpacing.medium) {
                        ForEach(ListColor.presets, id: \.name) { preset in
                            swatchButton(preset.color, name: preset.name, row: .card, isSelected: card.drawn == preset.color) {
                                card = preset.color
                                if ListPalette.second(second, on: preset.color) == nil { second = nil }
                            }
                        }
                    }
                    Text("Second Color")
                        .curatrText(.rowTitle)
                    Text("For the icon, and the labels and chips on its Entries.")
                        .curatrText(.secondary)
                    LazyVGrid(columns: columns, spacing: CuratrSpacing.medium) {
                        Button {
                            second = nil
                        } label: {
                            ListAutomaticSwatch(diameter: 44, isSelected: second == nil)
                                .curatrElevation(.pressable)
                        }
                        .buttonStyle(.curatr)
                        .accessibilityLabel("Automatic")
                        .accessibilityIdentifier("Second Automatic")
                        .accessibilityAddTraits(second == nil ? .isSelected : [])
                        ForEach(ListPalette.secondColors(for: card), id: \.hex) { color in
                            swatchButton(color, name: color.displayName, row: .second, isSelected: second?.drawn == color) {
                                second = color
                            }
                        }
                    }
                }
                .padding(.horizontal, CuratrSpacing.screenHorizontal)
                .padding(.bottom, CuratrSpacing.large)
            }
        }
        .padding(.top, CuratrSpacing.medium)
        .background(CuratrColor.background)
    }

    /// Which row a swatch is in, which tells the two rows' swatches of one colour apart for UI tests.
    private enum Row: String {
        case card = "Card"
        case second = "Second"
    }

    /// Tapping the one it already draws as changes nothing, what's stored included.
    private func swatchButton(_ color: ListColor, name: String, row: Row, isSelected: Bool, pick: @escaping () -> Void) -> some View {
        Button {
            if !isSelected { pick() }
        } label: {
            ListColorSwatch(color: color, diameter: 44, isSelected: isSelected)
                // A button here, so pressable (`CuratrElevation`); the swatch alone is a dot.
                .curatrElevation(.pressable)
        }
        .buttonStyle(.curatr)
        .accessibilityLabel(name.capitalized)
        .accessibilityIdentifier("\(row.rawValue) \(name.capitalized)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Automatic as a swatch: half black, half white, the two inks an icon takes without a second colour.
struct ListAutomaticSwatch: View {
    var diameter: CGFloat
    var isSelected = false

    var body: some View {
        Circle()
            .fill(ListColor.white.color)
            .overlay {
                Rectangle()
                    .fill(ListColor.black.color)
                    .frame(width: diameter / 2)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .clipShape(Circle())
            .frame(width: diameter, height: diameter)
            .curatrBorder(literal: Circle(), weight: isSelected ? .selected : .regular)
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
