import SwiftUI
import UIKit

/// Curatr's spinner: the system's own, tinted `CuratrColor.black` rather than left grey (#130,
/// #171). Not glass, so nothing to redraw, only to color. Set once at the app's root, so a new
/// `ProgressView` gets it without asking.
struct CuratrProgressViewStyle: ProgressViewStyle {
    func makeBody(configuration: Configuration) -> some View {
        // Inside a style, `ProgressView(configuration)` is the system's spinner, not this style again.
        ProgressView(configuration)
            .tint(CuratrColor.black)
    }

    /// Every `.refreshable`'s spinner in the same black. That one is UIKit's `UIRefreshControl`,
    /// which a `ProgressViewStyle` doesn't reach, so it's colored through the appearance proxy —
    /// once, at launch, before any is made.
    static func tintRefreshControls() {
        UIRefreshControl.appearance().tintColor = UIColor(CuratrColor.black)
    }
}

extension ProgressViewStyle where Self == CuratrProgressViewStyle {
    static var curatr: CuratrProgressViewStyle { CuratrProgressViewStyle() }
}

#Preview {
    VStack(spacing: CuratrSpacing.section) {
        ProgressView()
        ProgressView("Loading")
    }
    .progressViewStyle(.curatr)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(CuratrColor.background)
}
