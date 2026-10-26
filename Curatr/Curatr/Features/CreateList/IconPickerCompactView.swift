import PhotosUI
import SwiftUI
import UIKit

/// The compact image selector shown inline next to the Name field, mirroring the RN reference's
/// `IconPicker` in `compact` mode: a label above a fixed 70×50 box showing the chosen icon/photo
/// or a "+" placeholder. Labelled "Image" rather than "Icon" — the label a List owner sees for
/// this — since a List's visual identity (`ListIcon`) can now be a photo just as easily as a
/// symbol, and "Icon" alone would misname half of what's on offer. Tapping the box offers a
/// choice — take a photo, pick one from the library, or choose a curated symbol and colors —
/// rather than jumping straight into the symbol grid.
///
/// A photo is downscaled exactly as a Photo is (`PhotoDownscale`) and staged in `PhotoUploads`; the
/// flow holding this picker uploads it once the List saves (#105).
struct IconPickerCompactView: View {
    @Binding var icon: ListIcon?

    @Environment(PhotoUploads.self) private var uploads

    @State private var isChoiceDialogPresented = false
    @State private var isSymbolPickerPresented = false
    @State private var isPhotoLibraryPresented = false
    @State private var isCameraPresented = false
    @State private var photoPickerItem: PhotosPickerItem?
    @State private var photoLoadErrorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            Text("Image")
                .curatrText(.label)
            Button {
                isChoiceDialogPresented = true
            } label: {
                ListIconView(icon: icon)
                    .clipShape(RoundedRectangle(cornerRadius: photoMat > 0 ? CuratrRadius.large - photoMat : 0))
                    .padding(photoMat)
                    .frame(width: 70, height: 50)
                    .background(icon?.backgroundColor.color ?? CuratrColor.white)
                    .overlay(
                        RoundedRectangle(cornerRadius: CuratrRadius.large)
                            .stroke(CuratrColor.border, lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: CuratrRadius.large))
            }
            .buttonStyle(.curatr)
        }
        .curatrActionSheet(
            "Choose an Image",
            isPresented: $isChoiceDialogPresented,
            actions: (UIImagePickerController.isSourceTypeAvailable(.camera)
                ? [CuratrDialogAction("Take Photo") { isCameraPresented = true }]
                : [])
                + [
                    CuratrDialogAction("Choose from Library") { isPhotoLibraryPresented = true },
                    CuratrDialogAction("Choose Icon") { isSymbolPickerPresented = true },
                    .cancel(),
                ]
        )
        .photosPicker(isPresented: $isPhotoLibraryPresented, selection: $photoPickerItem, matching: .images)
        .onChange(of: photoPickerItem) { _, newValue in loadPickedPhoto(newValue) }
        // A photo picked and then swapped for something else before the List saved never uploads.
        // One already stored isn't staged here, so this leaves it alone — the save that drops it
        // deletes its bytes on the backend instead.
        .onChange(of: icon) { oldValue, newValue in
            // Recolouring a photo's card keeps the same photo, so that's no reason to drop it.
            if let photoID = oldValue?.photoID, photoID != newValue?.photoID {
                uploads.discard([photoID])
            }
        }
        .fullScreenCover(isPresented: $isCameraPresented) {
            CameraCaptureView { image in
                isCameraPresented = false
                guard let image else { return }
                Task {
                    if let jpeg = await Task.detached(operation: { PhotoDownscale.jpeg(from: image) }).value {
                        icon = .photo(uploads.stage(jpeg), backgroundColor: icon?.backgroundColor ?? .defaultBackgroundColor)
                    } else {
                        photoLoadErrorMessage = "That photo couldn't be used. Please try again."
                    }
                }
            }
            .ignoresSafeArea()
        }
        .curatrSheet(isPresented: $isSymbolPickerPresented) {
            IconPickerModalView(selection: $icon)
        }
        .curatrErrorDialog("Couldn't load photo", message: $photoLoadErrorMessage)
    }

    /// A photo shows on its card colour here too, as a thin mat, so a change of colour shows at once.
    private var photoMat: CGFloat {
        icon?.photoID != nil ? 4 : 0
    }

    private func loadPickedPhoto(_ item: PhotosPickerItem?) {
        guard let item else { return }
        Task {
            // Always reset, success or failure — otherwise picking the same photo again after
            // a failed load wouldn't re-trigger `onChange` (the item wouldn't have changed),
            // silently doing nothing a second time.
            defer { photoPickerItem = nil }
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let jpeg = await Task.detached(operation: { PhotoDownscale.jpeg(from: data) }).value else {
                photoLoadErrorMessage = "That photo couldn't be loaded. Please try a different one."
                return
            }
            icon = .photo(uploads.stage(jpeg), backgroundColor: icon?.backgroundColor ?? .defaultBackgroundColor)
        }
    }
}

/// Under the Name and Image row once the Image is a photo: the colour its card takes, matting the
/// photo, and that card as it will look in the grid.
struct PhotoCardColorSection: View {
    @Binding var icon: ListIcon?
    let name: String
    let description: String

    var body: some View {
        if let photoID = icon?.photoID {
            VStack(alignment: .leading, spacing: CuratrSpacing.medium) {
                ListIconColorRow(
                    title: "Card Color",
                    selection: Binding(
                        get: { icon?.backgroundColor ?? .defaultBackgroundColor },
                        set: { icon = .photo(photoID, backgroundColor: $0) }
                    ),
                    horizontalInset: 0
                )
                ListCardFace(details: ListDetails(
                    name: name.isEmpty ? "List Name" : name,
                    description: description,
                    icon: icon
                ))
                // One grid column's width, so the preview is the size the card will really be.
                .frame(width: 170)
                .accessibilityHidden(true)
            }
        }
    }
}
