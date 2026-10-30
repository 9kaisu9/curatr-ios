import SwiftUI
import UIKit

/// One row of a `CuratrMenu`: an optional icon and a label, red when it destroys something, and
/// a check when it's a choice that's currently made.
struct CuratrMenuItem {
    enum Role {
        case normal
        case destructive
    }

    let title: String
    let systemImage: String?
    let role: Role
    /// nil for an action; true or false for a choice among options, checked while it's the one
    /// in force.
    let isSelected: Bool?
    let action: () -> Void

    init(
        _ title: String,
        systemImage: String? = nil,
        role: Role = .normal,
        isSelected: Bool? = nil,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.role = role
        self.isSelected = isSelected
        self.action = action
    }
}

/// Curatr's menu, in place of the system's glass `Menu` (ADR-0012): tapping `label` opens a white
/// bordered card of `items`, anchored to it. Choosing a row, or tapping anywhere outside the card,
/// closes it; the chosen row's action runs once it has closed, so one that presents a sheet of its
/// own can.
struct CuratrMenu<Label: View>: View {
    let items: [CuratrMenuItem]
    @ViewBuilder let label: Label

    @State private var isPresented = false

    var body: some View {
        Button { isPresented = true } label: { label }
            .buttonStyle(.curatr)
            .accessibilityHint("Shows a menu")
            .curatrMenu(isPresented: $isPresented, items: items)
    }
}

/// A nav bar's "⋯": a `CuratrIconButton`-shaped circle opening a `CuratrMenu` of the screen's
/// less-used actions.
struct CuratrMoreMenu: View {
    let items: [CuratrMenuItem]

    var body: some View {
        CuratrMenu(items: items) {
            CuratrIconCircle(systemImage: "ellipsis")
                .accessibilityLabel("More")
        }
    }
}

extension View {
    /// Opens a `CuratrMenu`'s card of `items`, anchored to this view, while `isPresented` — for a
    /// trigger that isn't a tap: a List card's long-press.
    func curatrMenu(isPresented: Binding<Bool>, items: [CuratrMenuItem]) -> some View {
        modifier(CuratrMenuModifier(isPresented: isPresented, items: items))
    }

    /// Opens a `CuratrMenu` of `items` on a long-press, beside the tap this view keeps for itself —
    /// a List card, an Entry row. VoiceOver reaches the same items from the actions rotor. With no
    /// items, a long-press does nothing.
    func curatrLongPressMenu(items: [CuratrMenuItem]) -> some View {
        modifier(CuratrLongPressMenu(items: items))
    }
}

private struct CuratrLongPressMenu: ViewModifier {
    let items: [CuratrMenuItem]

    @State private var isPresented = false

    func body(content: Content) -> some View {
        content
            // Off while the menu is up, so the finger lifting after a long-press doesn't tap too.
            .disabled(isPresented)
            // Beside the view's own tap rather than instead of it, which a plain long-press would take.
            .simultaneousGesture(LongPressGesture(minimumDuration: 0.4).onEnded { _ in
                guard !items.isEmpty else { return }
                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                isPresented = true
            })
            .curatrMenu(isPresented: $isPresented, items: items)
            .accessibilityActions {
                ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                    Button(item.title, action: item.action)
                }
            }
    }
}

private struct CuratrMenuModifier: ViewModifier {
    @Binding var isPresented: Bool
    let items: [CuratrMenuItem]

    /// Says where the trigger sits on screen as the menu opens, for the card to open beside.
    @State private var anchorView = AnchorView()
    /// The chosen row's action, held until the menu has gone.
    @State private var chosen: (() -> Void)?

    func body(content: Content) -> some View {
        content
            .background(AnchorReader(view: anchorView).accessibilityHidden(true))
            .curatrOverlay(isPresented: $isPresented, onDismiss: runChosen) {
                CuratrMenuOverlay(items: items, anchorView: anchorView) { item in
                    chosen = item?.action
                    isPresented = false
                }
            }
    }

    private func runChosen() {
        let action = chosen
        chosen = nil
        action?()
    }
}

/// A plain view behind a menu's trigger, the same size as it, that says where it is in the window.
private final class AnchorView: UIView {}

private struct AnchorReader: UIViewRepresentable {
    let view: AnchorView

    func makeUIView(context: Context) -> AnchorView {
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ uiView: AnchorView, context: Context) {}
}

/// The open menu: an invisible scrim across the screen that closes it, and the card placed by its
/// trigger — below it if there's room, otherwise above, lined up with whichever edge of the trigger
/// is nearer the middle of the screen.
private struct CuratrMenuOverlay: View {
    let items: [CuratrMenuItem]
    let anchorView: AnchorView
    /// The row chosen, or nil for a tap outside.
    let onClose: (CuratrMenuItem?) -> Void

    /// Where the trigger is, read as the menu opens rather than tracked: SwiftUI isn't told when a
    /// `List` row's cell moves, as one does in Sort & Filter whenever a sort is added above it.
    @State private var anchor: CGRect = .zero
    @State private var cardSize: CGSize = .zero
    @State private var isShown = false
    /// Wider with larger type, up to the screen's width less its margins.
    @ScaledMetric(relativeTo: .body) private var preferredWidth: CGFloat = 260

    private static let gap: CGFloat = CuratrSpacing.small
    private static let margin: CGFloat = CuratrSpacing.large

    var body: some View {
        GeometryReader { screen in
            ZStack(alignment: .topLeading) {
                Color.black.opacity(0.001)
                    .contentShape(Rectangle())
                    .onTapGesture { onClose(nil) }
                    .accessibilityHidden(true)
                card(maxHeight: screen.size.height - 2 * Self.margin - screen.safeAreaInsets.top)
                    .frame(width: min(preferredWidth, screen.size.width - 2 * Self.margin))
                    .onGeometryChange(for: CGSize.self, of: \.size) { cardSize = $0 }
                    // Scaled before it's moved, so it grows from its own edge by the trigger rather
                    // than from where its frame sat before the move.
                    .scaleEffect(isShown ? 1 : 0.95, anchor: opensDownward(in: screen.size) ? .top : .bottom)
                    .offset(origin(in: screen.size, safeTop: screen.safeAreaInsets.top))
                    .opacity(isShown && cardSize != .zero ? 1 : 0)
            }
            .frame(width: screen.size.width, height: screen.size.height, alignment: .topLeading)
        }
        .ignoresSafeArea()
        .onAppear {
            anchor = anchorView.convert(anchorView.bounds, to: nil)
            withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) { isShown = true }
        }
        .accessibilityAction(.escape) { onClose(nil) }
    }

    private func card(maxHeight: CGFloat) -> some View {
        ViewThatFits(in: .vertical) {
            rows
            // Capped only when it scrolls: a cap on both would stretch a short menu to fill it.
            ScrollView { rows }
                .frame(maxHeight: maxHeight)
        }
        .background(CuratrColor.white)
        .overlay(RoundedRectangle(cornerRadius: CuratrRadius.large).stroke(CuratrColor.border, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: CuratrRadius.large))
        .accessibilityElement(children: .contain)
    }

    private var rows: some View {
        VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                if index > 0 {
                    Rectangle()
                        .fill(CuratrColor.lightGray)
                        .frame(height: 1)
                }
                CuratrMenuRow(item: item) { onClose(item) }
            }
        }
    }

    private func opensDownward(in screen: CGSize) -> Bool {
        anchor.maxY + Self.gap + cardSize.height <= screen.height - Self.margin
    }

    private func origin(in screen: CGSize, safeTop: CGFloat) -> CGSize {
        let width = min(preferredWidth, screen.width - 2 * Self.margin)
        let x = anchor.midX > screen.width / 2 ? anchor.maxX - width : anchor.minX
        let clampedX = min(max(x, Self.margin), screen.width - Self.margin - width)
        let y = opensDownward(in: screen)
            ? anchor.maxY + Self.gap
            : max(anchor.minY - Self.gap - cardSize.height, safeTop + Self.margin)
        return CGSize(width: clampedX, height: y)
    }
}

private struct CuratrMenuRow: View {
    let item: CuratrMenuItem
    let action: () -> Void

    @ScaledMetric(relativeTo: .body) private var iconWidth: CGFloat = 22
    @ScaledMetric(relativeTo: .body) private var minHeight: CGFloat = 48

    var body: some View {
        Button(action: action) {
            HStack(spacing: CuratrSpacing.medium) {
                if let systemImage = item.systemImage {
                    Image(systemName: systemImage)
                        .foregroundStyle(color)
                        .frame(width: iconWidth)
                        .accessibilityHidden(true)
                }
                Text(item.title)
                    .curatrText(.body, color: color)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: CuratrSpacing.small)
                if item.isSelected == true {
                    Image(systemName: "checkmark")
                        .curatrText(.control)
                        .accessibilityHidden(true)
                }
            }
            .padding(.horizontal, CuratrSpacing.large)
            .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.curatr)
        .accessibilityAddTraits(item.isSelected == true ? .isSelected : [])
    }

    private var color: Color {
        item.role == .destructive ? CuratrColor.error : CuratrColor.black
    }
}

#Preview {
    VStack(spacing: CuratrSpacing.section) {
        HStack {
            CuratrMenu(items: [
                CuratrMenuItem("Name", isSelected: true) {},
                CuratrMenuItem("Rating", isSelected: false) {},
                CuratrMenuItem("Date added", isSelected: false) {},
            ]) {
                Text("+ Sort By")
                    .curatrText(.button)
                    .padding(.horizontal, CuratrSpacing.large)
                    .frame(minHeight: 44)
                    .background(CuratrColor.white)
                    .curatrPillShape()
            }
            Spacer()
            CuratrMenu(items: [
                CuratrMenuItem("Edit List", systemImage: "pencil") {},
                CuratrMenuItem("Share List", systemImage: "person.badge.plus") {},
                CuratrMenuItem("Delete List", systemImage: "trash", role: .destructive) {},
            ]) {
                CuratrIconCircle(systemImage: "ellipsis")
                    .accessibilityLabel("More")
            }
        }
        Spacer()
    }
    .padding(CuratrSpacing.screenHorizontal)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(CuratrColor.background)
}
