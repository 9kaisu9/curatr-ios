import SwiftUI
import UIKit

extension View {
    /// Opens `photoIDs` full screen, at whichever `shown` names, when a tile sets it; closing sets it
    /// back to `nil`. Swiping pages between them, and each pinches or double-taps to zoom.
    func photoViewer(_ photoIDs: [PhotoID], shown: Binding<PhotoID?>) -> some View {
        curatrOverlay(isPresented: Binding(
            get: { shown.wrappedValue != nil },
            set: { if !$0 { shown.wrappedValue = nil } }
        )) {
            PhotoViewer(photoIDs: photoIDs, initial: shown.wrappedValue) { shown.wrappedValue = nil }
        }
    }
}

/// A Photo — or a List's photo icon — the whole of it, on black: the full bytes once they've come,
/// the tile's thumbnail until then. Several page side to side, counted at the top. Curatr's ×
/// closes it (ADR-0012), with no system chrome around it.
struct PhotoViewer: View {
    let photoIDs: [PhotoID]
    let onClose: () -> Void

    @State private var selection: PhotoID?
    /// Faded in on appearing and out before closing, since `curatrOverlay` brings no entrance.
    @State private var isShown = false

    init(photoIDs: [PhotoID], initial: PhotoID?, onClose: @escaping () -> Void) {
        self.photoIDs = photoIDs
        self.onClose = onClose
        _selection = State(initialValue: initial ?? photoIDs.first)
    }

    var body: some View {
        ZStack {
            CuratrColor.black.ignoresSafeArea()
            TabView(selection: $selection) {
                ForEach(photoIDs, id: \.self) { photoID in
                    PhotoViewerPage(photoID: photoID)
                        .tag(Optional(photoID))
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .ignoresSafeArea()
        }
        .overlay(alignment: .top) { topBar }
        .opacity(isShown ? 1 : 0)
        .statusBarHidden()
        .onAppear {
            withAnimation(.easeOut(duration: 0.2)) { isShown = true }
        }
    }

    private var topBar: some View {
        ZStack {
            if photoIDs.count > 1, let selection, let index = photoIDs.firstIndex(of: selection) {
                Text("\(index + 1) of \(photoIDs.count)")
                    .curatrText(.control, color: CuratrColor.white)
                    .accessibilityIdentifier("PhotoViewerCount")
            }
            HStack {
                Spacer()
                CuratrIconButton(systemImage: "xmark", accessibilityLabel: "Close photo", action: close)
            }
        }
        .padding(.horizontal, CuratrSpacing.screenHorizontal)
        .padding(.top, CuratrSpacing.small)
    }

    private func close() {
        withAnimation(.easeIn(duration: 0.15)) {
            isShown = false
        } completion: {
            onClose()
        }
    }
}

/// One page of `PhotoViewer`: the Photo's thumbnail at once if it's been seen, then its full bytes
/// in its place. A Photo staged on this device shows from memory, already full size.
private struct PhotoViewerPage: View {
    let photoID: PhotoID

    @Environment(PhotoUploads.self) private var uploads
    @Environment(\.photoStore) private var photoStore
    @Environment(\.photoImageCache) private var photoImageCache
    @State private var loaded: UIImage?
    @State private var isLoading = true

    var body: some View {
        ZStack {
            if let image = loaded ?? photoImageCache.cachedImage(for: photoID) {
                ZoomableImage(image: image)
                    // Centred on the whole screen, not the part below the notch.
                    .ignoresSafeArea()
                    .accessibilityLabel("Photo")
            } else if isLoading {
                ProgressView().tint(CuratrColor.white)
            } else {
                Image(systemName: "photo")
                    .font(.system(size: 40))
                    .foregroundStyle(CuratrColor.gray)
                    .accessibilityLabel("Photo unavailable")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: photoID) { await load() }
    }

    private func load() async {
        if let jpeg = uploads.localJPEG(for: photoID), let image = UIImage(data: jpeg) {
            loaded = image
        } else {
            if loaded == nil {
                loaded = await photoImageCache.lookUp(photoID, in: photoStore).image
            }
            if let full = await photoImageCache.fullImage(for: photoID, in: photoStore) {
                loaded = full
            }
        }
        isLoading = false
    }
}

/// `image` fitted to the screen, pinching and double-tapping to zoom: a `UIScrollView`, which
/// gets the feel of the system's own photo viewers — the zoom's limits, its bounce, the pan once
/// zoomed — and, while unzoomed, leaves a side swipe to the pager it sits in.
private struct ZoomableImage: UIViewRepresentable {
    let image: UIImage

    func makeUIView(context: Context) -> ZoomingImageView {
        ZoomingImageView()
    }

    func updateUIView(_ view: ZoomingImageView, context: Context) {
        view.show(image)
    }
}

private final class ZoomingImageView: UIScrollView, UIScrollViewDelegate {
    private let imageView = UIImageView()
    private var fittedForBounds: CGSize = .zero

    init() {
        super.init(frame: .zero)
        delegate = self
        minimumZoomScale = 1
        maximumZoomScale = 4
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        decelerationRate = .fast
        imageView.contentMode = .scaleAspectFit
        addSubview(imageView)

        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(doubleTapped))
        doubleTap.numberOfTapsRequired = 2
        addGestureRecognizer(doubleTap)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// A new picture of the same Photo — the full bytes after the thumbnail — keeps the zoom: it
    /// has the same shape, so only a different one is fitted afresh.
    func show(_ image: UIImage) {
        guard imageView.image !== image else { return }
        let reshaped = imageView.image.map { $0.size.width * image.size.height != $0.size.height * image.size.width } ?? true
        imageView.image = image
        if reshaped { fittedForBounds = .zero }
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        guard bounds.size != fittedForBounds, let image = imageView.image, image.size.width > 0, image.size.height > 0 else {
            return
        }
        fittedForBounds = bounds.size
        zoomScale = 1
        let scale = min(bounds.width / image.size.width, bounds.height / image.size.height)
        let fitted = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        imageView.frame = CGRect(origin: .zero, size: fitted)
        contentSize = fitted
        centerImage()
    }

    func viewForZooming(in scrollView: UIScrollView) -> UIView? {
        imageView
    }

    func scrollViewDidZoom(_ scrollView: UIScrollView) {
        centerImage()
    }

    /// Inset so a picture smaller than the screen either way sits in its middle, not its corner.
    private func centerImage() {
        let horizontal = max(0, (bounds.width - contentSize.width) / 2)
        let vertical = max(0, (bounds.height - contentSize.height) / 2)
        contentInset = UIEdgeInsets(top: vertical, left: horizontal, bottom: vertical, right: horizontal)
    }

    @objc private func doubleTapped(_ recognizer: UITapGestureRecognizer) {
        if zoomScale > minimumZoomScale {
            setZoomScale(minimumZoomScale, animated: true)
        } else {
            let point = recognizer.location(in: imageView)
            let scale: CGFloat = 2.5
            let size = CGSize(width: bounds.width / scale, height: bounds.height / scale)
            zoom(to: CGRect(origin: CGPoint(x: point.x - size.width / 2, y: point.y - size.height / 2), size: size), animated: true)
        }
    }
}
