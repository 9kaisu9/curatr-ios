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
            CuratrColor.surface
            PhotoImage(photoID: photoID, isRemovable: onRemove != nil) { placeholder }
        }
        .frame(width: width, height: height)
        .curatrShape(.image)
        .overlay(alignment: .topTrailing) {
            if let onRemove {
                Button(action: onRemove) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(CuratrColor.onButton)
                        .frame(width: 22, height: 22)
                        .curatrShape(.iconButton, fill: CuratrColor.button, border: CuratrColor.buttonBorder, elevation: .pressable)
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
            .foregroundStyle(CuratrColor.faint)
    }
}
