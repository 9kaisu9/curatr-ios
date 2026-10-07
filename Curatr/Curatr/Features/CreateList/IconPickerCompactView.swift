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
                .font(.muli(13, bold: true))
                .foregroundStyle(CuratrColor.gray)
            Button {
                isChoiceDialogPresented = true
            } label: {
                ListIconView(icon: icon)
                    .frame(width: 70, height: 50)
                    .overlay(
                        RoundedRectangle(cornerRadius: CuratrRadius.large)
                            .stroke(CuratrColor.border, lineWidth: 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: CuratrRadius.large))
            }
            .buttonStyle(.curatr)
        }
        .confirmationDialog("Choose an Image", isPresented: $isChoiceDialogPresented, titleVisibility: .visible) {
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button("Take Photo") { isCameraPresented = true }
            }
            Button("Choose from Library") { isPhotoLibraryPresented = true }
            Button("Choose Icon") { isSymbolPickerPresented = true }
            Button("Cancel", role: .cancel) {}
        }
        .photosPicker(isPresented: $isPhotoLibraryPresented, selection: $photoPickerItem, matching: .images)
        .onChange(of: photoPickerItem) { _, newValue in loadPickedPhoto(newValue) }
        // A photo picked and then swapped for something else before the List saved never uploads.
        // One already stored isn't staged here, so this leaves it alone — the save that drops it
        // deletes its bytes on the backend instead.
        .onChange(of: icon) { oldValue, _ in
            if let photoID = oldValue?.photoID {
                uploads.discard([photoID])
            }
        }
        .fullScreenCover(isPresented: $isCameraPresented) {
            CameraCaptureView { image in
                isCameraPresented = false
                guard let image else { return }
                Task {
                    if let jpeg = await Task.detached(operation: { PhotoDownscale.jpeg(from: image) }).value {
                        icon = .photo(uploads.stage(jpeg))
                    } else {
                        photoLoadErrorMessage = "That photo couldn't be used. Please try again."
                    }
                }
            }
            .ignoresSafeArea()
        }
        .sheet(isPresented: $isSymbolPickerPresented) {
            IconPickerModalView(selection: $icon)
        }
        .alert(
            "Couldn't load photo",
            isPresented: Binding(
                get: { photoLoadErrorMessage != nil },
                set: { if !$0 { photoLoadErrorMessage = nil } }
            )
        ) {
            Button("OK", role: .cancel) { photoLoadErrorMessage = nil }
        } message: {
            Text(photoLoadErrorMessage ?? "")
        }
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
            icon = .photo(uploads.stage(jpeg))
        }
    }
}
