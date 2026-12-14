import SwiftUI

/// A List's icon, filling whatever frame it's given: the symbol as a sticker (`ListSymbolStickerView`)
/// on its card colour, the photo cropped to fill (fetched as any Photo is, through `PhotoImage`), or —
/// unset, or a photo with no bytes to show — the plain "+" placeholder CONTEXT.md asks for. Shared
/// by the List's card, the shared-List preview, the icon picker and Create/Edit List so a List looks
/// the same in each; the List's own screen draws its symbol on a dotted band instead (`ListHeader`).
struct ListIconView: View {
    let icon: ListIcon?
    var cardColor: ListColor = .defaultCard
    /// Its second colour, which a symbol's glyph takes; nil for automatic.
    var secondColor: ListColor?
    var symbolSize: CGFloat = 22

    /// A sticker's square against `symbolSize`, the size a bare glyph took: room for its border
    /// and shadow round a glyph about as big as before.
    private static let stickerScale: CGFloat = 1.8

    @Environment(\.curatrAppearance) private var appearance

    private var palette: ListPalette { ListPalette(card: cardColor, second: secondColor, in: appearance) }

    var body: some View {
        switch icon {
        case let .symbol(name):
            ListSymbolStickerView(symbol: name, palette: palette, side: symbolSize * Self.stickerScale)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(palette.card.color)
        case let .photo(photoID):
            PhotoImage(photoID: photoID) { placeholder }
        case .none:
            placeholder
        }
    }

    private var placeholder: some View {
        Image(systemName: "plus")
            .font(.system(size: symbolSize))
            .foregroundStyle(CuratrColor.secondaryText)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(CuratrColor.surface)
    }
}
