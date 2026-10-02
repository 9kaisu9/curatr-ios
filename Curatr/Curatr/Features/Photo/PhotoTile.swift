import SwiftUI

/// One Photo, wherever it's shown. A Photo staged or uploaded on this device shows from memory;
/// any other is fetched through a signed URL from `photoStore`. One whose upload failed says so,
/// over the Photo itself, with Retry — only that Photo, never its Entry (CONTEXT.md, Photo).
///
/// A Photo with no URL to show — bytes that never arrived from a session that ended mid-upload, or
/// a List this Account no longer sees — renders as the empty tile, not an error.
struct PhotoTile: View {
    let photoID: PhotoID
    var width: CGFloat = 70
    var height: CGFloat = 70
    /// Shown as × in the corner when set: the editing screens' way to remove a Photo.
    var onRemove: (() -> Void)?

    @Environment(PhotoUploads.self) private var uploads
    @Environment(\.photoStore) private var photoStore
    @State private var remoteURL: URL?

    var body: some View {
        ZStack {
            CuratrColor.white
            image
            overlay
        }
        .frame(width: width, height: height)
        .clipShape(RoundedRectangle(cornerRadius: CuratrSpacing.cardPadding))
        .overlay(RoundedRectangle(cornerRadius: CuratrSpacing.cardPadding).stroke(CuratrColor.border, lineWidth: 1))
        .overlay(alignment: .topTrailing) {
            if let onRemove {
                Button(action: onRemove) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(CuratrColor.white)
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(CuratrColor.black))
                }
                .buttonStyle(.curatr)
                .offset(x: 6, y: -6)
                .accessibilityLabel("Remove photo")
            }
        }
        .task(id: photoID) { await fetchRemoteURLIfNeeded() }
    }

    @ViewBuilder
    private var image: some View {
        if let jpeg = uploads.localJPEG(for: photoID), let uiImage = UIImage(data: jpeg) {
            Image(uiImage: uiImage).resizable().scaledToFill()
        } else if let remoteURL {
            AsyncImage(url: remoteURL) { phase in
                if let image = phase.image {
                    image.resizable().scaledToFill()
                } else {
                    placeholder
                }
            }
        } else {
            placeholder
        }
    }

    private var placeholder: some View {
        Image(systemName: "photo")
            .font(.system(size: min(width, height) * 0.35))
            .foregroundStyle(CuratrColor.lightGray)
    }

    @ViewBuilder
    private var overlay: some View {
        switch uploads.state(of: photoID) {
        case .uploading:
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(CuratrColor.white.opacity(0.5))
        case .failed:
            Button {
                Task { await uploads.retry(photoID) }
            } label: {
                VStack(spacing: 2) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 14, weight: .bold))
                    Text("Retry")
                        .font(.muli(11, bold: true))
                }
                .foregroundStyle(CuratrColor.error)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(CuratrColor.white.opacity(0.8))
            }
            .buttonStyle(.curatr)
            .accessibilityLabel("Photo didn't upload. Retry")
        case .staged, .uploaded, nil:
            EmptyView()
        }
    }

    private func fetchRemoteURLIfNeeded() async {
        guard uploads.localJPEG(for: photoID) == nil else { return }
        remoteURL = try? await photoStore.signedURLs(for: [photoID])[photoID]
    }
}
