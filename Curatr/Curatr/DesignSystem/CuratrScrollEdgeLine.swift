import SwiftUI

/// The line that marks where a scroll view's content goes under a header — a `CuratrNavBar`, a
/// `CuratrModalHeader`, home's header row, or a search field pinned above a sheet's list.
///
/// At rest, with nothing beneath the header, there is no line and the header sits on the screen's
/// own ground. Once the content has scrolled up under it, a line in Curatr's border black, as wide as a sheet's border,
/// appears along the scroll view's top edge, so the content is seen to slide under the header
/// rather than be cut off flat. Drawn by Curatr itself, never the system's scroll-edge effect
/// (ADR-0012).
///
/// It goes on the scroll view, not the header, so a header needs no wiring to whatever scrolls
/// beneath it: the scroll view's top edge is the header's bottom edge, or the bottom of whatever
/// fixed row sits between them. Pulling to refresh never shows it. `isEnabled: false` keeps it
/// off — an Entry while its buttons float over it, where the content runs to the top of the
/// screen.
///
/// `atBottom` draws the same line along the bottom edge, for a fixed bar below the scroll view
/// (a List flow's Back/Next), while there's content still to scroll up from under it.
private struct CuratrScrollEdgeLine: ViewModifier {
    let isEnabled: Bool
    let atBottom: Bool

    @State private var isScrolled = false
    @State private var hasMoreBelow = false

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentOffset.y + geometry.contentInsets.top > 0.5
            } action: { _, isScrolled in
                self.isScrolled = isScrolled
            }
            .onScrollGeometryChange(for: Bool.self) { geometry in
                geometry.contentSize.height + geometry.contentInsets.bottom
                    - (geometry.contentOffset.y + geometry.containerSize.height) > 0.5
            } action: { _, hasMoreBelow in
                self.hasMoreBelow = hasMoreBelow
            }
            .overlay(alignment: .top) { line(isShown: isEnabled && isScrolled) }
            .overlay(alignment: .bottom) { line(isShown: isEnabled && atBottom && hasMoreBelow) }
    }

    private func line(isShown: Bool) -> some View {
        CuratrEdgeLine()
            .opacity(isShown ? 1 : 0)
            .animation(.easeOut(duration: 0.15), value: isShown)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Curatr's one edge line, wherever one thing meets another across the screen: the scroll-edge
/// line, a floating nav bar's once revealed, and the foot of a hero picture. In the border's black
/// at a sheet's border's width, so every such line reads as the same edge. Also the rules between an
/// Entry's Fields (`EntrySpecSheet`), which run down as well as across (`isVertical`).
struct CuratrEdgeLine: View {
    var isVertical = false

    @Environment(\.curatrDrawing) private var drawing
    @Environment(\.curatrPage) private var page
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let width = max(1, CuratrBorderWeight.regular.width(in: drawing))
        Rectangle()
            .fill(CuratrColor.border)
            .frame(width: isVertical ? width : nil, height: isVertical ? nil : width)
            // In the ground's chrome: light's black on a List's own colours, even in dark mode.
            .environment(\.colorScheme, page.chrome ?? colorScheme)
            .accessibilityHidden(true)
    }
}

extension View {
    /// Shows the scroll-edge line along this scroll view's top edge once its content has scrolled
    /// up under the header above it, and, `atBottom`, along its bottom edge while there's more below.
    func curatrScrollEdgeLine(isEnabled: Bool = true, atBottom: Bool = false) -> some View {
        modifier(CuratrScrollEdgeLine(isEnabled: isEnabled, atBottom: atBottom))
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
                        .curatrBorder(.card)
                }
            }
            .padding(.horizontal, CuratrSpacing.screenHorizontal)
        }
        .curatrScrollEdgeLine()
    }
    .background(CuratrColor.background)
}
