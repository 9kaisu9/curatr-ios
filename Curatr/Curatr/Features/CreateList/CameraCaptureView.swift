import SwiftUI
import UIKit

/// Wraps `UIImagePickerController`'s camera source — SwiftUI has no native camera-capture view.
/// Presented full-screen (matching the system camera UI's own chrome) rather than as a sheet.
/// `onCapture` receives the resized JPEG, or `nil` if the owner cancelled.
struct CameraCaptureView: UIViewControllerRepresentable {
    var onCapture: (Data?) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(onCapture: onCapture)
    }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let onCapture: (Data?) -> Void

        init(onCapture: @escaping (Data?) -> Void) {
            self.onCapture = onCapture
        }

        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            let image = info[.originalImage] as? UIImage
            onCapture(image?.resizedListIconJPEG())
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            onCapture(nil)
        }
    }
}

extension UIImage {
    /// Downscaled JPEG data for a List icon — an icon renders small and purely decorative (per
    /// CONTEXT.md's List entry), so there's no reason to hold a multi-megapixel original in
    /// memory for something that never displays larger than a thumbnail.
    func resizedListIconJPEG() -> Data? {
        let maxDimension: CGFloat = 400
        let quality: CGFloat = 0.8
        let scale = min(1, maxDimension / max(size.width, size.height))
        let targetSize = CGSize(width: size.width * scale, height: size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: targetSize)
        let resized = renderer.image { _ in draw(in: CGRect(origin: .zero, size: targetSize)) }
        return resized.jpegData(compressionQuality: quality)
    }
}
