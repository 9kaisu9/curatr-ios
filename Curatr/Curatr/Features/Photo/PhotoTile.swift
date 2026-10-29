import SwiftUI

/// One Photo as a tile, wherever an Entry's Photos are shown: `PhotoImage` — from memory or a signed
/// URL, with Retry over one whose upload failed — framed and bordered. A Photo with no URL to show
/// renders as the empty tile, not an error — except on the editing screens, where one whose bytes
/// never reached Storage says it didn't upload, beside the × that removes it (#149).
struct PhotoTile: View {
    let photoID: PhotoID
    var width: CGFloat = 70
    var height: CGFloat = 70
    /// Shown as × in the corner when set: the editing screens' way to remove a Photo.
    var onRemove: (() -> Void)?

    var body: some View {
        ZStack {
            CuratrColor.white
            PhotoImage(photoID: photoID, isRemovable: onRemove != nil) { placeholder }
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: CuratrSpacing.cardPadding))
        .overlay(RoundedRectangle(cornerRadius: CuratrSpacing.cardPadding).stroke(CuratrColor.border, lineWidth: 1))
        .overlay(alignment: .topTrailing) {
            if let onRemove {
                Button(action: onRemove) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(CuratrColor.black)
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(CuratrColor.white))
                        .overlay(Circle().stroke(CuratrColor.border, lineWidth: 1))
                }
                .buttonStyle(.curatr)
                .offset(x: 6, y: -6)
                .accessibilityLabel("Remove photo")
            }
        }
    }

    private var placeholder: some View {
        Image(systemName: "photo")
            .font(.system(size: min(width, height) * 0.35))
            .foregroundStyle(CuratrColor.lightGray)
    }
}
