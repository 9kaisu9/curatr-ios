import SwiftUI

/// The full icon-picker sheet: a header with a close button, a search field, and the symbols a List
/// can take (`ListSymbolCatalog`), grouped under a heading per theme, or as one run of matches while
/// searching. Each is drawn as the sticker it'll be (`ListSymbolStickerView`) in the List's own
/// colours, picked under its Name; tapping one picks it and closes the sheet.
struct IconPickerModalView: View {
    @Binding var selection: ListIcon?
    var cardColor: ListColor = .defaultCard
    var secondColor: ListColor?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.curatrAppearance) private var appearance
    @State private var searchQuery = ""

    /// The sticker inside each 70-point cell, leaving room round its border and shadow.
    private static let stickerSide: CGFloat = 54

    private let columns = [GridItem(.adaptive(minimum: 70), spacing: CuratrSpacing.medium)]

    var body: some View {
        VStack(spacing: 0) {
            CuratrModalHeader(title: "Choose Icon", onClose: { dismiss() })
            searchField
            divider
            if filteredOptions.isEmpty {
                emptyState
            } else {
                iconGrid
            }
        }
        .background(CuratrColor.background)
    }

    private var divider: some View {
        Rectangle()
            .fill(CuratrColor.border)
            .frame(height: 1)
    }

    private var searchField: some View {
        HStack(spacing: CuratrSpacing.small) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(CuratrColor.faint)
            TextField("Search icons...", text: $searchQuery)
                .curatrText(.body)
            if !searchQuery.isEmpty {
                Button {
                    searchQuery = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(CuratrColor.faint)
                }
                .buttonStyle(.curatr)
            }
        }
        .curatrFieldPill()
        .padding(.horizontal, CuratrSpacing.screenHorizontal)
        .padding(.vertical, CuratrSpacing.medium)
    }

    private var iconGrid: some View {
        ScrollView {
            LazyVGrid(columns: columns, alignment: .leading, spacing: CuratrSpacing.medium) {
                if searchQuery.trimmingCharacters(in: .whitespaces).isEmpty {
                    ForEach(ListSymbolCatalog.sections, id: \.title) { section in
                        Section {
                            ForEach(section.symbols, id: \.name, content: iconButton)
                        } header: {
                            Text(section.title)
                                .curatrText(.sectionTitle)
                                .accessibilityAddTraits(.isHeader)
                                .padding(.top, CuratrSpacing.small)
                        }
                    }
                } else {
                    ForEach(filteredOptions, id: \.name, content: iconButton)
                }
            }
            .padding(CuratrSpacing.screenHorizontal)
        }
        .curatrScrollEdgeLine()
    }

    private func iconButton(for symbol: ListSymbolCatalog.Symbol) -> some View {
        let palette = ListPalette(card: cardColor, second: secondColor, in: appearance)
        let isSelected = selectedSymbolName == symbol.name
        return Button {
            selection = .symbol(name: symbol.name)
            dismiss()
        } label: {
            ListSymbolStickerView(symbol: symbol.name, palette: palette, side: Self.stickerSide)
                .frame(width: 70, height: 70)
                .curatrShape(
                    .card,
                    fill: palette.card.color,
                    border: isSelected ? CuratrColor.text : CuratrColor.border,
                    weight: isSelected ? .selected : .regular,
                    elevation: .pressable
                )
        }
        .buttonStyle(.curatr)
        .accessibilityLabel(symbol.label)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    /// The picker's symbol for the current selection — an older List's `car.fill` shows as `car` —
    /// or `nil` if nothing's selected yet or the selection is a photo instead of a symbol.
    private var selectedSymbolName: String? {
        if case let .symbol(name) = selection { return ListSymbolCatalog.canonical(name) }
        return nil
    }

    private var emptyState: some View {
        VStack(spacing: CuratrSpacing.medium) {
            Spacer()
            Image(systemName: "magnifyingglass")
                .font(.system(size: 48))
                .foregroundStyle(CuratrColor.faint)
            Text("No icons found")
                .curatrText(.sectionTitle, color: CuratrColor.secondaryText)
            Spacer()
        }
    }

    private var filteredOptions: [ListSymbolCatalog.Symbol] {
        ListSymbolCatalog.search(searchQuery)
    }
}
