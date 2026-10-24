import SwiftUI

/// A List's icon, filling whatever frame it's given: the symbol on its background, the photo
/// cropped to fill (fetched as any Photo is, through `PhotoImage`), or — unset, or a photo with no
/// bytes to show — the plain "+" placeholder CONTEXT.md asks for. Shared by the List browser's rows
/// and the icon picker's preview so a List looks the same in both places.
struct ListIconView: View {
    let icon: ListIcon?
    var symbolSize: CGFloat = 22

    var body: some View {
        switch icon {
        case let .symbol(name, iconColor, backgroundColor):
            Image(systemName: name)
                .font(.system(size: symbolSize))
                .foregroundStyle(iconColor.color)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(backgroundColor.color)
        case let .photo(photoID, _):
            PhotoImage(photoID: photoID) { placeholder }
        case .none:
            placeholder
        }
    }

    private var placeholder: some View {
        Image(systemName: "plus")
            .font(.system(size: symbolSize))
            .foregroundStyle(CuratrColor.gray)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(CuratrColor.white)
    }
}
