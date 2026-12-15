import SwiftUI

extension View {
    /// Presents `content` over everything on screen — sheets included — with nothing of the
    /// system's own around it: no glass, no slide-up, no background. Curatr's menus and dialogs draw
    /// themselves in it, scrim and all (ADR-0012).
    ///
    /// It's a full-screen cover with a clear background, presented and dismissed without the
    /// cover's animation however `isPresented` was changed, so `content` brings its own entrance.
    /// `onDismiss` runs once it has fully gone, which is when an action that presents something
    /// else of its own (a Report sheet) can safely run.
    func curatrOverlay<Content: View>(
        isPresented: Binding<Bool>,
        onDismiss: @escaping () -> Void = {},
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        modifier(CuratrOverlayModifier(isPresented: isPresented, onDismiss: onDismiss, overlay: content))
    }
}

private struct CuratrOverlayModifier<Overlay: View>: ViewModifier {
    @Binding var isPresented: Bool
    let onDismiss: () -> Void
    @ViewBuilder let overlay: () -> Overlay

    /// Follows `isPresented`, but always changed with animations off: the transaction a cover is
    /// presented in decides whether it slides up, and the caller's may well animate.
    @State private var isCoverShown = false

    @Environment(\.curatrPage) private var page

    func body(content: Content) -> some View {
        content
            .fullScreenCover(isPresented: $isCoverShown, onDismiss: onDismiss) {
                overlay()
                    .curatrPage(.standard)
                    // Curatr's own, so dark in dark mode over a List's content too
                    // (`curatrLightContent()`), but light over a List's own colours (`CuratrPage.chrome`).
                    .curatrSurroundings()
                    .environment(\.colorScheme, chrome)
                    .presentationBackground(.clear)
            }
            .onChange(of: isPresented, initial: true) { _, isPresented in
                // Long enough for any menu's or dialog's entrance to settle.
                if isPresented { HighFrameRate.request(for: 0.5) }
                withoutAnimation { isCoverShown = isPresented }
            }
            .onChange(of: isCoverShown) { _, isCoverShown in
                if !isCoverShown, isPresented { isPresented = false }
            }
    }

    @Environment(\.curatrAppearance) private var appearance

    private var chrome: ColorScheme { page.chrome ?? appearance }

    private func withoutAnimation(_ change: () -> Void) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction, change)
    }
}

/// Asks for the screen's top frame rate (120 Hz on ProMotion) for a moment, while a menu or dialog
/// animates. A ProMotion screen idles at a low rate, and the system raises it for its own
/// animations and for scrolling, but not for SwiftUI's — so without this a Curatr card slides in
/// at a fraction of the rate a native sheet does, and looks choppy beside it. An app's request
/// above 60 Hz counts only with `CADisableMinimumFrameDurationOnPhone` in Info.plist.
///
/// The request is a display link that does nothing but name the rate it wants, kept alive until
/// the latest moment any caller asked for.
@MainActor
final class HighFrameRate: NSObject {
    private static let shared = HighFrameRate()

    private var link: CADisplayLink?
    private var until: CFTimeInterval = 0

    static func request(for duration: CFTimeInterval) {
        shared.request(until: CACurrentMediaTime() + duration)
    }

    private func request(until deadline: CFTimeInterval) {
        until = max(until, deadline)
        guard link == nil else { return }
        let link = CADisplayLink(target: self, selector: #selector(tick))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    @objc private func tick(_ link: CADisplayLink) {
        guard link.timestamp >= until else { return }
        link.invalidate()
        self.link = nil
    }
}
