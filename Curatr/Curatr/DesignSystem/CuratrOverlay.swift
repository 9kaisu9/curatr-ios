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

    func body(content: Content) -> some View {
        content
            .fullScreenCover(isPresented: $isCoverShown, onDismiss: onDismiss) {
                overlay()
                    .presentationBackground(.clear)
            }
            .onChange(of: isPresented, initial: true) { _, isPresented in
                withoutAnimation { isCoverShown = isPresented }
            }
            .onChange(of: isCoverShown) { _, isCoverShown in
                if !isCoverShown, isPresented { isPresented = false }
            }
    }

    private func withoutAnimation(_ change: () -> Void) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction, change)
    }
}
