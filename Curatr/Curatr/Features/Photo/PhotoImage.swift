import SwiftUI

/// A Photo's picture, filling whatever frame it's given, with no chrome of its own — `PhotoTile`
/// and `ListIconView` each frame it their own way. One staged or uploaded on this device shows from
/// memory; any other is fetched through a signed URL from `photoStore`, and kept in
/// `photoImageCache` so it shows at once next time. One with no URL to show — bytes that never
/// arrived, or a List this Account no longer sees — renders as `placeholder`.
///
/// A fetched Photo is its thumbnail, sized for a tile. Where `showsFullBytes`, for a picture too big
/// for that (`HeroPhoto`), the thumbnail is only the stand-in until its full bytes arrive.
///
/// Over the picture, the upload's progress, or Retry for one that failed — only that Photo, never
/// what holds it (CONTEXT.md, Photo). Where it can be removed, "didn't upload" for one whose bytes
/// nobody holds (`PhotoOverlay`).
struct PhotoImage<Placeholder: View>: View {
    let photoID: PhotoID
    /// Whether whoever's looking can remove the Photo from here, as the editing screens can.
    var isRemovable = false
    var showsFullBytes = false
    /// Told the picture each time one shows — what a List's screen measures to pick the status
    /// bar's colour over it.
    var onShow: ((UIImage) -> Void)?
    @ViewBuilder let placeholder: () -> Placeholder

    @Environment(PhotoUploads.self) private var uploads
    @Environment(\.photoStore) private var photoStore
    @Environment(\.photoImageCache) private var photoImageCache
    @State private var lookup: PhotoLookup?
    @State private var fullImage: UIImage?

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
                .onAppear { onShow?(uiImage) }
        } else if let remote = shownFullImage ?? lookup?.image ?? photoImageCache.cachedImage(for: photoID) {
            Image(uiImage: remote).resizable().scaledToFill()
                .onAppear { onShow?(remote) }
        } else {
            placeholder()
        }
    }

    private var shownFullImage: UIImage? {
        guard showsFullBytes else { return nil }
        return fullImage ?? photoImageCache.cachedFullImage(for: photoID)
    }

    @ViewBuilder
    private var overlay: some View {
        switch PhotoOverlay(uploadState: uploads.state(of: photoID), lookup: lookup, isRemovable: isRemovable) {
        case .uploading:
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(CuratrColor.surface.opacity(0.5))
        case .retry:
            Button {
                Task { await uploads.retry(photoID) }
            } label: {
                UploadProblemBadge(systemImage: "arrow.clockwise", text: "Retry")
            }
            .buttonStyle(.curatr)
            .accessibilityLabel("Photo didn't upload. Retry")
        case .notUploaded:
            UploadProblemBadge(systemImage: "exclamationmark.triangle", text: "Didn't upload")
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Photo didn't upload")
        case .none:
            EmptyView()
        }
    }

    private func fetchRemoteImageIfNeeded() async {
        lookup = nil
        fullImage = nil
        guard uploads.localJPEG(for: photoID) == nil else { return }
        lookup = await photoImageCache.lookUp(photoID, in: photoStore)
        if showsFullBytes, lookup?.image != nil {
            fullImage = await photoImageCache.fullImage(for: photoID, in: photoStore)
        }
    }
}

/// A Photo's upload gone wrong, in red over a veiled picture: Retry, or that it didn't upload.
private struct UploadProblemBadge: View {
    let systemImage: String
    let text: String

    var body: some View {
        VStack(spacing: 2) {
            Image(systemName: systemImage)
                .font(.system(size: 14, weight: .bold))
            Text(text)
                .curatrText(.caption, color: CuratrColor.error)
                .multilineTextAlignment(.center)
        }
        .foregroundStyle(CuratrColor.error)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(CuratrColor.surface.opacity(0.8))
    }
}
