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
    /// The glyph's colour: the text's, like the rest of Curatr's chrome.
    static var color: Color { CuratrColor.text }
}

/// The mark as a control: an icon button's face holding a black heart — filled while the Entry is a
/// Favorite, an outline while it isn't — with the house press feedback. White, like every other
/// icon button (ADR-0013): the heart, not the face around it, says whether it's on. Reads to VoiceOver as a "Favorite" switch, with its on/off state.
struct FavoriteToggle: View {
    @Binding var isFavorite: Bool

    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button {
            isFavorite.toggle()
        } label: {
            CuratrIconFace(systemImage: isFavorite ? FavoriteMark.glyph : FavoriteMark.offGlyph)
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
    /// Set for a badge on its own fill, as on a map pin's Rating colour. Otherwise the text's colour
    /// where it sits: the ground's, like an Entry's Name beside it, so white on a black page whatever
    /// the appearance, and Curatr's own on a card.
    var color: Color?

    @Environment(\.curatrPage) private var page

    var body: some View {
        Image(systemName: FavoriteMark.glyph)
            .font(.system(size: size))
            .foregroundStyle(color ?? page.text)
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
                // In light mode's colours, as on its List; the Favorite mark follows the ground (#289).
                RatingBadge(rating: rating)
                    .curatrLightContent()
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
