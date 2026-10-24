import SwiftUI

/// The Favorite mark (#192), the one component that draws it everywhere in the app, in two forms:
/// `FavoriteToggle`, which sets or clears it, and `FavoriteBadge`, which only shows it. Both draw
/// `FavoriteMark.glyph`, a placeholder until #191 picks the real one: choosing it means changing
/// this file, plus the Share Link page's equivalent in `worker/src/render.ts`.
enum FavoriteMark {
    /// The SF Symbol for a Favorite, filled.
    static let glyph = "heart.fill"
    /// The same, outlined: the toggle while it's off.
    static let offGlyph = "heart"
    /// The glyph's colour: black, like the rest of Curatr's chrome.
    static let color = CuratrColor.black
}

/// The mark as a control: a bordered circle holding a black heart — filled while the Entry is a
/// Favorite, an outline while it isn't — with the house press feedback. `background` is white on
/// a form, and the nav bar's grey on the Entry screen. Reads to VoiceOver as a "Favorite" switch, with its on/off state.
struct FavoriteToggle: View {
    @Binding var isFavorite: Bool
    var background: Color = CuratrColor.white

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button {
            isFavorite.toggle()
        } label: {
            CuratrIconCircle(
                systemImage: isFavorite ? FavoriteMark.glyph : FavoriteMark.offGlyph,
                background: background,
                foreground: FavoriteMark.color
            )
            .opacity(isEnabled ? 1 : 0.4)
        }
        .buttonStyle(.curatr)
        .accessibilityRepresentation {
            Toggle("Favorite", isOn: $isFavorite)
        }
        .accessibilityIdentifier("FavoriteToggle")
    }
}

/// The mark as display only, for an Entry that is a Favorite: in its row, on its map pin and card,
/// and in the Entry screen's nav bar, drawn there as a circle, for someone who can't change it. Shown only on a Favorite; an Entry that
/// isn't one shows nothing.
struct FavoriteBadge: View {
    var size: CGFloat = 16

    var body: some View {
        Image(systemName: FavoriteMark.glyph)
            .font(.system(size: size))
            .foregroundStyle(FavoriteMark.color)
            .accessibilityLabel("Favorite")
            .accessibilityIdentifier("FavoriteBadge")
    }
}

/// What an Entry's row shows after its Name: the Favorite mark on a Favorite, then the Rating when
/// `showsRating`. Kept together, so the mark reads as one of the Entry's values, not part of its
/// Name.
struct EntryRowMarks: View {
    let isFavorite: Bool
    let showsRating: Bool
    let rating: Double?

    var body: some View {
        HStack(spacing: CuratrSpacing.small) {
            if isFavorite {
                FavoriteBadge()
            }
            if showsRating {
                RatingBadge(rating: rating)
            }
        }
    }
}

#Preview {
    @Previewable @State var isFavorite = true
    HStack(spacing: CuratrSpacing.medium) {
        FavoriteToggle(isFavorite: $isFavorite)
        FavoriteToggle(isFavorite: .constant(false))
        FavoriteBadge()
    }
    .padding()
    .background(CuratrColor.background)
}
