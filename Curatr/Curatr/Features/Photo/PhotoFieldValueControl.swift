import SwiftUI

/// A Photo Field's value on the Add Entry and Edit Entry forms: its Photos in a row, each removable,
/// and a "+" tile while it holds fewer than `FieldValue.maxPhotosPerField`.
struct PhotoFieldValueControl: View {
    @Binding var value: FieldValue?

    @Environment(PhotoUploads.self) private var uploads
    @State private var isChoosingSource = false

    private var photoIDs: [PhotoID] {
        value?.photoIDs ?? []
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: CuratrSpacing.medium) {
                ForEach(photoIDs, id: \.self) { photoID in
                    PhotoTile(photoID: photoID) {
                        uploads.discard([photoID])
                        value = FieldValue.photos(photoIDs, removing: photoID)
                    }
                }
                if photoIDs.count < FieldValue.maxPhotosPerField {
                    AddPhotoTile { isChoosingSource = true }
                }
            }
            // Room for each tile's × to overhang without being clipped by the scroll view.
            .padding(.top, 6)
            .padding(.trailing, 6)
        }
        .photoSourcePicker(
            isPresented: $isChoosingSource,
            maxSelectionCount: FieldValue.maxPhotosPerField - photoIDs.count
        ) { picked in
            value = FieldValue.photos(photoIDs, adding: picked)
            // Anything past the limit was staged but won't be saved.
            uploads.discard(picked.filter { !(value?.photoIDs ?? []).contains($0) })
        }
    }
}

/// A Photo Field's Photos, read-only, on the Entry screen. A tap opens one full screen (`onOpen`).
struct PhotoFieldValueRow: View {
    let photoIDs: [PhotoID]
    let onOpen: (PhotoID) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: CuratrSpacing.medium) {
                ForEach(photoIDs, id: \.self) { photoID in
                    Button { onOpen(photoID) } label: {
                        PhotoTile(photoID: photoID, width: 96, height: 96)
                    }
                    .buttonStyle(.curatr)
                    .accessibilityLabel("Open photo")
                }
            }
        }
    }
}
