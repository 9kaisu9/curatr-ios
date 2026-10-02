import PhotosUI
import SwiftUI
import UIKit

extension View {
    /// Offers the two ways to get a Photo — take one, or pick from the library — and hands back the
    /// picked Photos already downscaled (`PhotoDownscale`) and staged in `PhotoUploads`, so a caller
    /// only ever deals in `PhotoID`s. The original image never leaves this modifier.
    func photoSourcePicker(
        isPresented: Binding<Bool>,
        maxSelectionCount: Int = 1,
        onPicked: @escaping ([PhotoID]) -> Void
    ) -> some View {
        modifier(PhotoSourcePicker(isPresented: isPresented, maxSelectionCount: maxSelectionCount, onPicked: onPicked))
    }
}

private struct PhotoSourcePicker: ViewModifier {
    @Binding var isPresented: Bool
    let maxSelectionCount: Int
    let onPicked: ([PhotoID]) -> Void

    @Environment(PhotoUploads.self) private var uploads
    @State private var isLibraryPresented = false
    @State private var isCameraPresented = false
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var loadErrorMessage: String?

    func body(content: Content) -> some View {
        content
            .confirmationDialog("Add a Photo", isPresented: $isPresented, titleVisibility: .hidden) {
                if UIImagePickerController.isSourceTypeAvailable(.camera) {
                    Button("Take Photo") { isCameraPresented = true }
                }
                Button("Choose from Library") { isLibraryPresented = true }
                Button("Cancel", role: .cancel) {}
            }
            .photosPicker(
                isPresented: $isLibraryPresented,
                selection: $pickerItems,
                maxSelectionCount: max(maxSelectionCount, 1),
                matching: .images
            )
            .onChange(of: pickerItems) { _, items in loadPicked(items) }
            .fullScreenCover(isPresented: $isCameraPresented) {
                CameraCaptureView { image in
                    isCameraPresented = false
                    guard let image else { return }
                    Task {
                        let jpeg = await Task.detached { PhotoDownscale.jpeg(from: image) }.value
                        if let jpeg {
                            onPicked([uploads.stage(jpeg)])
                        } else {
                            loadErrorMessage = "That photo couldn't be used. Please try again."
                        }
                    }
                }
                .ignoresSafeArea()
            }
            .alert(
                "Couldn't add photo",
                isPresented: Binding(get: { loadErrorMessage != nil }, set: { if !$0 { loadErrorMessage = nil } })
            ) {
                Button("OK", role: .cancel) { loadErrorMessage = nil }
            } message: {
                Text(loadErrorMessage ?? "")
            }
    }

    private func loadPicked(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty else { return }
        Task {
            // Reset whatever happens, so picking the same photos again still registers as a change.
            defer { pickerItems = [] }
            var staged: [PhotoID] = []
            var failed = false
            for item in items {
                // Loaded as the original bytes (HEIC, usually) and downscaled off the main thread.
                guard let data = try? await item.loadTransferable(type: Data.self),
                      let jpeg = await Task.detached(operation: { PhotoDownscale.jpeg(from: data) }).value else {
                    failed = true
                    continue
                }
                staged.append(uploads.stage(jpeg))
            }
            if !staged.isEmpty {
                onPicked(staged)
            }
            if failed {
                loadErrorMessage = "Some photos couldn't be loaded. Please try different ones."
            }
        }
    }
}
