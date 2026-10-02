import SwiftUI

/// An Entry's Main Photo in miniature, or the empty tile when it has none — an ordinary state,
/// never an error.
struct MainPhotoThumbnail: View {
    var photoID: PhotoID?
    var size: CGFloat = 56

    var body: some View {
        if let photoID {
            PhotoTile(photoID: photoID, width: size, height: size)
        } else {
            empty
        }
    }

    private var empty: some View {
        ZStack {
            CuratrColor.white
            Image(systemName: "photo")
                .font(.system(size: size * 0.35))
                .foregroundStyle(CuratrColor.lightGray)
        }
        .frame(width: size, height: size)
        .overlay(RoundedRectangle(cornerRadius: CuratrSpacing.cardPadding).stroke(CuratrColor.border, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: CuratrSpacing.cardPadding))
    }
}

/// An Entry's Rating as a pill, or "Unrated" — a distinct state from a Rating of zero (CONTEXT.md,
/// Rating).
struct RatingBadge: View {
    let rating: Double?

    var body: some View {
        Text(rating.map { $0.formatted(.number.precision(.fractionLength(1))) } ?? "Unrated")
            .font(.muli(15, bold: true))
            .foregroundStyle(rating == nil ? CuratrColor.gray : CuratrColor.black)
            .padding(.horizontal, CuratrSpacing.medium)
            .frame(height: 32)
            .background(rating == nil ? CuratrColor.white : CuratrColor.rating)
            .curatrPillShape()
    }
}
