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
struct IconPickerCompactView: View {
    @Binding var icon: ListIcon?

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
                preview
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
        .fullScreenCover(isPresented: $isCameraPresented) {
            CameraCaptureView { data in
                if let data {
                    icon = .photo(data)
                }
                isCameraPresented = false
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

    @ViewBuilder
    private var preview: some View {
        switch icon {
        case let .symbol(name, iconColor, backgroundColor):
            Image(systemName: name)
                .font(.system(size: 22))
                .foregroundStyle(iconColor.color)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(backgroundColor.color)
        case let .photo(data):
            if let uiImage = UIImage(data: data) {
                Image(uiImage: uiImage)
                    .resizable()
                    .scaledToFill()
            } else {
                placeholder
            }
        case .none:
            placeholder
        }
    }

    private var placeholder: some View {
        Image(systemName: "plus")
            .font(.system(size: 22))
            .foregroundStyle(CuratrColor.gray)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(CuratrColor.white)
    }

    private func loadPickedPhoto(_ item: PhotosPickerItem?) {
        guard let item else { return }
        Task {
            // Always reset, success or failure — otherwise picking the same photo again after
            // a failed load wouldn't re-trigger `onChange` (the item wouldn't have changed),
            // silently doing nothing a second time.
            defer { photoPickerItem = nil }
            guard let data = try? await item.loadTransferable(type: Data.self),
                  let uiImage = UIImage(data: data),
                  let resized = uiImage.resizedListIconJPEG() else {
                photoLoadErrorMessage = "That photo couldn't be loaded. Please try a different one."
                return
            }
            icon = .photo(resized)
        }
    }
}
