import SwiftUI

/// A photo leading its screen: run edge to edge and up under the status bar, with the nav bar's
/// buttons floating over it — a List's photo icon (`ListHeader`), an Entry's Main Photo
/// (`EntryHeader`). A tap opens it whole.
///
/// It scrolls up at a little over half the page's speed and stretches when the page is pulled
/// down (`heroPicture`). Once it shows, its top strip — what's behind the status bar, as it shows
/// cropped to fill — is measured, and `overPhoto` says whether black or white reads best there. A
/// faint fade behind the clock and battery, towards the other colour, keeps a top that's light in
/// one corner and dark in another readable either way.
struct HeroPhoto: View {
    let photoID: PhotoID
    /// Where the nav bar's bottom edge is, in global space: how far down the fade runs.
    let barBottom: CGFloat
    /// How tall the status bar is: the strip of the photo measured for its colour.
    let statusBarHeight: CGFloat
    let accessibilityLabel: String
    @Binding var overPhoto: StatusBarColor?
    let onOpen: () -> Void

    @State private var shownPhoto: UIImage?
    @State private var photoSize: CGSize = .zero

    static let height: CGFloat = 340

    var body: some View {
        Button(action: onOpen) {
            Color.clear
                .overlay {
                    PhotoImage(photoID: photoID, showsFullBytes: true, onShow: { shownPhoto = $0; measure() }) {
                        Rectangle().fill(CuratrColor.faint)
                    }
                }
                .clipped()
                .overlay(alignment: .top) { statusBarFade }
                .heroPicture(height: Self.height)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
        .onGeometryChange(for: CGSize.self, of: \.size) { photoSize = $0; measure() }
        .onChange(of: statusBarHeight) { measure() }
    }

    private var statusBarFade: some View {
        LinearGradient(
            colors: [statusBarFadeColor, .clear],
            startPoint: .top,
            endPoint: .bottom
        )
        .frame(height: barBottom)
        .allowsHitTesting(false)
    }

    /// Whatever helps the status bar read: darker under a white one, lighter under a black one. Until
    /// the photo is measured the bar reads as it does on the ground, so the fade is the ground's.
    private var statusBarFadeColor: Color {
        switch overPhoto {
        case .white: Color.black.opacity(0.35)
        case .black: Color.white.opacity(0.5)
        case .ground, nil: CuratrColor.background.opacity(0.5)
        }
    }

    private func measure() {
        guard let shownPhoto,
              let luminance = StatusBarColor.luminance(ofTop: statusBarHeight, of: shownPhoto, filling: photoSize)
        else { return }
        overPhoto = .over(luminance: luminance)
    }
}

extension View {
    /// Lays this out as a screen's leading picture: full width and `height` tall, scrolling slower
    /// than the page and stretching on pull, with a line beneath.
    func heroPicture(height: CGFloat) -> some View {
        frame(height: height)
            .frame(maxWidth: .infinity)
            // Up: a little over half the page's speed, sliding under its own bottom edge.
            .visualEffect { content, proxy in
                content.offset(y: max(0, -proxy.frame(in: .scrollView).minY) * 0.45)
            }
            .clipped()
            // Down, past the top: grown from its foot to fill the gap pulling opens above it.
            // After the clip, which would otherwise cut the grown part off at the old top edge.
            .visualEffect { content, proxy in
                content.scaleEffect((height + max(0, proxy.frame(in: .scrollView).minY)) / height, anchor: .bottom)
            }
            .overlay(alignment: .bottom) {
                Rectangle().fill(CuratrColor.border).frame(height: 1)
            }
    }
}
