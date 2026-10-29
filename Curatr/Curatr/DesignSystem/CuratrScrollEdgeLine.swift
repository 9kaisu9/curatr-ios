import SwiftUI

/// The line that marks where a scroll view's content goes under a header — a `CuratrNavBar`, a
/// `CuratrModalHeader`, home's header row, or a search field pinned above a sheet's list.
///
/// At rest, with nothing beneath the header, there is no line and the header sits on the screen's
/// own ground. Once the content has scrolled up under it, a 1pt line in Curatr's border black
/// appears along the scroll view's top edge, so the content is seen to slide under the header
/// rather than be cut off flat. Drawn by Curatr itself, never the system's scroll-edge effect
/// (ADR-0012).
///
/// It goes on the scroll view, not the header, so a header needs no wiring to whatever scrolls
/// beneath it: the scroll view's top edge is the header's bottom edge, or the bottom of whatever
/// fixed row sits between them. Pulling to refresh never shows it. `isEnabled: false` keeps it
/// off — an Entry while its buttons float over it, where the content runs to the top of the
/// screen.
private struct CuratrScrollEdgeLine: ViewModifier {
    let isEnabled: Bool

    @State private var isScrolled = false

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top > 0.5
            } action: { _, isScrolled in
                self.isScrolled = isScrolled
            }
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(CuratrColor.border)
                    .frame(height: 1)
                    .opacity(isEnabled && isScrolled ? 1 : 0)
                    .animation(.easeOut(duration: 0.15), value: isScrolled)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
    }
}

extension View {
    /// Shows the scroll-edge line along this scroll view's top edge once its content has scrolled
    /// up under the header above it.
    func curatrScrollEdgeLine(isEnabled: Bool = true) -> some View {
        modifier(CuratrScrollEdgeLine(isEnabled: isEnabled))
    }
}

#Preview {
    VStack(spacing: 0) {
        CuratrModalHeader(title: "Create List", onClose: {})
        ScrollView {
            VStack(spacing: CuratrSpacing.medium) {
                ForEach(0..<20) { index in
                    Text("Row \(index)")
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(CuratrSpacing.cardPadding)
                        .overlay(RoundedRectangle(cornerRadius: CuratrRadius.large).stroke(CuratrColor.border))
                }
            }
            .padding(.horizontal, CuratrSpacing.screenHorizontal)
        }
        .curatrScrollEdgeLine()
    }
    .background(CuratrColor.background)
}
