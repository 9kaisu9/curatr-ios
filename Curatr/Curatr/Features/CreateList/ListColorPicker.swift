import SwiftUI

/// One of a List's two colours in Create and Edit List, under its Name: a swatch and its hex. While
/// this colour is still on its default, it says "Default" and shows the colour the List actually
/// draws in (`ListColorPair`). Tapping it opens `ListColorSheet` from the bottom.
struct ListColorField: View {
    let title: String
    @Binding var selection: ListColor
    /// What this colour draws as while it's on its default; otherwise nil.
    var drawnAsDefault: Color?

    @State private var isPickerPresented = false

    var body: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            Text(title)
                .curatrText(.rowTitle)
            Button {
                isPickerPresented = true
            } label: {
                HStack(spacing: CuratrSpacing.small) {
                    ListColorSwatch(fill: drawnAsDefault ?? selection.color, diameter: 28)
                    Text(drawnAsDefault == nil ? selection.hex : "Default")
                        .curatrText(.body)
                    Spacer(minLength: 0)
                }
                .curatrFieldPill()
            }
            .buttonStyle(.curatr)
            .accessibilityLabel("\(title), \(drawnAsDefault == nil ? selection.accessibilityName : "Default")")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .curatrSheet(isPresented: $isPickerPresented, detents: [.medium]) {
            ListColorSheet(title: title, selection: $selection)
        }
    }
}

/// Picks a List colour: a preset swatch, or any colour typed as a hex code. Either takes effect
/// at once; there's nothing to confirm.
struct ListColorSheet: View {
    let title: String
    @Binding var selection: ListColor

    @Environment(\.dismiss) private var dismiss
    @State private var hexText: String

    init(title: String, selection: Binding<ListColor>) {
        self.title = title
        self._selection = selection
        self._hexText = State(initialValue: String(selection.wrappedValue.hex.dropFirst()))
    }

    private let columns = Array(repeating: GridItem(.flexible(), spacing: CuratrSpacing.medium), count: 5)

    var body: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.large) {
            CuratrModalHeader(title: title, onClose: { dismiss() })
            LazyVGrid(columns: columns, spacing: CuratrSpacing.medium) {
                ForEach(ListColor.presets, id: \.name) { preset in
                    Button {
                        selection = preset.color
                        hexText = String(preset.color.hex.dropFirst())
                    } label: {
                        ListColorSwatch(
                            color: preset.color,
                            diameter: 44,
                            isSelected: selection == preset.color
                        )
                        // A button here, so pressable (`CuratrElevation`); the swatch alone is a dot.
                        .curatrElevation(.pressable)
                    }
                    .buttonStyle(.curatr)
                    .accessibilityLabel(preset.name.capitalized)
                    .accessibilityAddTraits(selection == preset.color ? .isSelected : [])
                }
            }
            .padding(.horizontal, CuratrSpacing.screenHorizontal)
            hexField
                .padding(.horizontal, CuratrSpacing.screenHorizontal)
            Spacer(minLength: 0)
        }
        .padding(.top, CuratrSpacing.medium)
        .background(CuratrColor.background)
    }

    private var hexField: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            Text("Hex")
                .curatrText(.rowTitle)
            HStack(spacing: CuratrSpacing.small) {
                ListColorSwatch(color: selection, diameter: 28)
                Text("#")
                    .curatrText(.body, color: CuratrColor.secondaryText)
                TextField("FFFFFF", text: $hexText)
                    .curatrText(.body)
                    .tint(CuratrColor.text)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .onChange(of: hexText) { _, newValue in
                        // Six hex digits and nothing else; the colour follows once they make one.
                        let digits = String(newValue.uppercased().filter(\.isHexDigit).prefix(6))
                        if digits != newValue { hexText = digits }
                        if let color = ListColor(hex: digits) { selection = color }
                    }
            }
            .curatrFieldPill()
        }
    }
}

/// A colour as a bordered circle; selected, its border thickens.
struct ListColorSwatch: View {
    let fill: Color
    var diameter: CGFloat
    var isSelected = false

    init(color: ListColor, diameter: CGFloat, isSelected: Bool = false) {
        self.init(fill: color.color, diameter: diameter, isSelected: isSelected)
    }

    init(fill: Color, diameter: CGFloat, isSelected: Bool = false) {
        self.fill = fill
        self.diameter = diameter
        self.isSelected = isSelected
    }

    var body: some View {
        // A dot of the colour whatever the look: it shows the colour, it isn't a control's shape.
        Circle()
            .fill(fill)
            .frame(width: diameter, height: diameter)
            .curatrBorder(literal: Circle(), weight: isSelected ? .selected : .regular)
    }
}
