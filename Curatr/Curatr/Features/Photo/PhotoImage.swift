import SwiftUI

/// A Photo's picture, filling whatever frame it's given, with no chrome of its own — `PhotoTile`
/// and `ListIconView` each frame it their own way. One staged or uploaded on this device shows from
/// memory; any other is fetched through a signed URL from `photoStore`, and kept in
/// `photoImageCache` so it shows at once next time. One with no URL to show — bytes that never
/// arrived, or a List this Account no longer sees — renders as `placeholder`.
///
/// Over the picture, the upload's progress, or Retry for one that failed — only that Photo, never
/// what holds it (CONTEXT.md, Photo). Where it can be removed, "didn't upload" for one whose bytes
/// nobody holds (`PhotoOverlay`).
struct PhotoImage<Placeholder: View>: View {
    let photoID: PhotoID
    /// Whether whoever's looking can remove the Photo from here, as the editing screens can.
    var isRemovable = false
    @ViewBuilder let placeholder: () -> Placeholder

    @Environment(PhotoUploads.self) private var uploads
    @Environment(\.photoStore) private var photoStore
    @Environment(\.photoImageCache) private var photoImageCache
    @State private var lookup: PhotoLookup?

    var body: some View {
        ZStack {
            image
            overlay
        }
        .task(id: photoID) { await fetchRemoteImageIfNeeded() }
    }

    @ViewBuilder
    private var image: some View {
        if let jpeg = uploads.localJPEG(for: photoID), let uiImage = UIImage(data: jpeg) {
            Image(uiImage: uiImage).resizable().scaledToFill()
        } else if let remote = lookup?.image ?? photoImageCache.cachedImage(for: photoID) {
            Image(uiImage: remote).resizable().scaledToFill()
        } else {
            placeholder()
        }
    }

    @ViewBuilder
    private var overlay: some View {
        switch PhotoOverlay(uploadState: uploads.state(of: photoID), lookup: lookup, isRemovable: isRemovable) {
        case .uploading:
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(CuratrColor.white.opacity(0.5))
        case .retry:
            Button {
                Task { await uploads.retry(photoID) }
            } label: {
                VStack(spacing: 2) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 14, weight: .bold))
                    Text("Retry")
                        .curatrText(.caption, color: CuratrColor.error)
                }
                .foregroundStyle(CuratrColor.error)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(CuratrColor.white.opacity(0.8))
            }
            .buttonStyle(.curatr)
            .accessibilityLabel("Photo didn't upload. Retry")
        case .notUploaded:
            VStack(spacing: 2) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 14, weight: .bold))
                Text("Didn't upload")
                    .curatrText(.caption, color: CuratrColor.error)
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(CuratrColor.error)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(CuratrColor.white.opacity(0.8))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Photo didn't upload")
        case .none:
            EmptyView()
        }
    }

    private func fetchRemoteImageIfNeeded() async {
        lookup = nil
        guard uploads.localJPEG(for: photoID) == nil else { return }
        lookup = await photoImageCache.lookUp(photoID, in: photoStore)
    }
}
