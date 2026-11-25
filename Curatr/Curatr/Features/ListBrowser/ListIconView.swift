import SwiftUI

/// A List's icon, filling whatever frame it's given: the symbol in the List's font colour on its
/// card colour, the photo cropped to fill (fetched as any Photo is, through `PhotoImage`), or —
/// unset, or a photo with no bytes to show — the plain "+" placeholder CONTEXT.md asks for. Shared
/// by the List's card, the shared-List preview, the icon picker and Create/Edit List so a List looks
/// the same in each; the List's own screen draws its symbol on a dotted band instead (`ListHeader`).
struct ListIconView: View {
    let icon: ListIcon?
    var cardColor: ListColor = .defaultCard
    var fontColor: ListColor = .defaultFont
    var symbolSize: CGFloat = 22

    var body: some View {
        switch icon {
        case let .symbol(name):
            Image(systemName: name)
                .font(.system(size: symbolSize))
                .foregroundStyle(ListColorPair(card: cardColor, font: fontColor).drawnFont)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(ListColorPair(card: cardColor, font: fontColor).drawnCard)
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
