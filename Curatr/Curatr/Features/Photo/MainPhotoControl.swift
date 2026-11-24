import SwiftUI

/// An Entry's Main Photo on the Add Entry and Edit Entry forms: an empty tile to add one, or the
/// Photo with × to remove it. Always optional (CONTEXT.md, Main Photo).
struct MainPhotoControl: View {
    @Binding var mainPhoto: PhotoID?

    @Environment(PhotoUploads.self) private var uploads
    @State private var isChoosingSource = false

    var body: some View {
        Group {
            if let mainPhoto {
                PhotoTile(photoID: mainPhoto, width: 70, height: 50) {
                    uploads.discard([mainPhoto])
                    self.mainPhoto = nil
                }
            } else {
                AddPhotoTile(width: 70, height: 50) { isChoosingSource = true }
            }
        }
        .photoSourcePicker(isPresented: $isChoosingSource) { picked in
            mainPhoto = picked.first
        }
    }
}

/// The empty "+" tile that starts adding a Photo.
struct AddPhotoTile: View {
    var width: CGFloat = 70
    var height: CGFloat = 70
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "plus")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(CuratrColor.text)
                .frame(width: width, height: height)
                // A picture's corners, as the Photo it adds will have, but raised: it's a button.
                .curatrShape(.image, fill: CuratrColor.atRest, elevation: .pressable)
        }
        .buttonStyle(.curatr)
        .accessibilityLabel("Add photo")
    }
}
