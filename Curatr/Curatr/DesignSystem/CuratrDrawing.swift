import SwiftUI

/// The part a shape plays on screen, which a theme draws its own way (#262). A screen asks for a
/// role, never for a radius, a capsule or a border width.
indirect enum CuratrShapeRole: Hashable {
    /// A card or tile on the page: a List card, a section's card, a menu, a dialog, a big choice.
    case card
    /// A smaller box set into a page: a moderation notice, one choice in a Report's list.
    case panel
    /// A pill button, a chip, a toggle, or a label in the same shape (a Rating).
    case pill
    /// Somewhere to type or pick a value: a text field, a date, a number.
    case field
    /// A button that's only an icon: back, ×, ⋯, +, the mic.
    case iconButton
    /// A checkbox's box, on or off.
    case checkbox
    /// A photo, a thumbnail, the empty picture in its place, and the + that adds one.
    case image
    /// A mark that only says something and can't be tapped: a page dot, the sheet's grabber, a
    /// badge's disc.
    case indicator
    /// Set `by` points inside a shape playing `in`, its corners following that shape's: a List
    /// card's photo, matted inside the card.
    case nested(in: CuratrShapeRole, by: CGFloat)
}

/// How a corner is drawn.
enum CuratrCorner: Equatable {
    case radius(CGFloat)
    /// Fully rounded ends, whatever the height.
    case capsule
    /// A circle, for a control whose frame is square.
    case circle
}

/// A shadow, as a context menu casts it (`CuratrElevation`).
struct CuratrShadow: Equatable {
    var color: Color
    var radius: CGFloat
    var x: CGFloat
    var y: CGFloat
}

/// What a tappable control does while a finger is on it, beside its haptic: it shrinks a little in
/// place, under the finger, whatever the control. It never moves or casts a shadow (#276).
struct CuratrPress: Equatable {
    /// The scale of a pressed control.
    var scale: CGFloat
    var animation: Animation = .spring(response: 0.25, dampingFraction: 0.6)
}

/// How Curatr draws controls: their corners, their border, a menu's shadow and their press. Only
/// how they're drawn, never layout: spacing, sizes and where controls sit stay outside it, and no
/// role changes a control's size.
struct CuratrDrawing: Equatable {
    var card: CuratrCorner
    var panel: CuratrCorner
    var pill: CuratrCorner
    var field: CuratrCorner
    var iconButton: CuratrCorner
    var checkbox: CuratrCorner
    var image: CuratrCorner
    var indicator: CuratrCorner
    /// A sheet's top corners. A radius alone, since that's all the system takes for a sheet.
    var sheetRadius: CGFloat
    /// The width every border shows, drawn inside its shape.
    var borderWidth: CGFloat
    /// The width of a border marking what's chosen, or where a drag will land.
    var selectedBorderWidth: CGFloat
    /// The shadow on a context menu (`CuratrElevation.menu`), the one thing that casts one; `nil`
    /// draws none.
    var menuShadow: CuratrShadow?
    var press: CuratrPress

    func corner(for role: CuratrShapeRole) -> CuratrCorner {
        switch role {
        case .card: card
        case .panel: panel
        case .pill: pill
        case .field: field
        case .iconButton: iconButton
        case .checkbox: checkbox
        case .image: image
        case .indicator: indicator
        case let .nested(outer, inset):
            switch corner(for: outer) {
            case let .radius(radius): .radius(max(0, radius - inset))
            case let round: round
            }
        }
    }
}

/// A role's shape, as the theme corners it.
struct CuratrRoleShape: InsettableShape {
    let corner: CuratrCorner
    var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        switch corner {
        case let .radius(radius): RoundedRectangle(cornerRadius: radius).inset(by: inset).path(in: rect)
        case .capsule: Capsule().inset(by: inset).path(in: rect)
        case .circle: Circle().inset(by: inset).path(in: rect)
        }
    }

    func inset(by amount: CGFloat) -> CuratrRoleShape {
        CuratrRoleShape(corner: corner, inset: inset + amount)
    }
}

/// How heavy a border is: the theme's own, or heavier for what's chosen or where a drag will land.
enum CuratrBorderWeight {
    case regular
    case selected

    func width(in drawing: CuratrDrawing) -> CGFloat {
        switch self {
        case .regular: drawing.borderWidth
        case .selected: drawing.selectedBorderWidth
        }
    }
}

extension View {
    /// Draws this view in the shape the theme gives `role`: filled, clipped to it, and bordered
    /// inside it, so clipping never cuts the border and its width means the same everywhere.
    /// `elevation` says what it is, for Curatr's rule on what casts a shadow (`CuratrElevation`).
    func curatrShape(
        _ role: CuratrShapeRole,
        fill: Color? = nil,
        border: Color? = CuratrColor.border,
        weight: CuratrBorderWeight = .regular,
        dash: [CGFloat] = [],
        elevation: CuratrElevation = .flat
    ) -> some View {
        modifier(CuratrShapeModifier(role: role, fill: fill, border: border, weight: weight, dash: dash))
            .curatrElevation(elevation)
    }

    /// Only the border of `role`'s shape, drawn inside it over this view, which stays unclipped: for
    /// a mark over something that draws its own shape (where a drag will land), or a shape that
    /// stays literal.
    func curatrBorder(
        _ role: CuratrShapeRole,
        color: Color = CuratrColor.border,
        weight: CuratrBorderWeight = .regular
    ) -> some View {
        modifier(CuratrBorderModifier(role: role, color: color, weight: weight))
    }

    /// `curatrBorder` round a shape that stays the same whatever the look, such as a profile
    /// picture's circle. The caller says why.
    func curatrBorder<S: InsettableShape>(
        literal shape: S,
        color: Color = CuratrColor.border,
        weight: CuratrBorderWeight = .regular
    ) -> some View {
        modifier(CuratrLiteralBorderModifier(shape: shape, color: color, weight: weight))
    }

    /// Casts the shadow for `elevation` (`CuratrElevation.shadow(in:)`). Flattened first, or SwiftUI
    /// shadows each layer and an unclipped border gets a doubled outline.
    func curatrElevation(_ elevation: CuratrElevation) -> some View {
        modifier(CuratrElevationModifier(elevation: elevation))
    }

    /// Taps land anywhere in `role`'s shape.
    func curatrContentShape(_ role: CuratrShapeRole) -> some View {
        modifier(CuratrContentShapeModifier(role: role))
    }
}

private struct CuratrShapeModifier: ViewModifier {
    let role: CuratrShapeRole
    let fill: Color?
    let border: Color?
    let weight: CuratrBorderWeight
    let dash: [CGFloat]

    @Environment(\.colorScheme) private var appearance
    private var drawing: CuratrDrawing { .neobrutalism(for: appearance) }

    func body(content: Content) -> some View {
        let shape = CuratrRoleShape(corner: drawing.corner(for: role))
        content
            // On its own surface, not the screen's ground (`CuratrPage`).
            .curatrPage(.standard)
            .background(fill ?? .clear)
            .clipShape(shape)
            .overlay {
                if let border {
                    CuratrBorderStroke(shape: shape, color: border, width: weight.width(in: drawing), dash: dash)
                }
            }
    }
}

private struct CuratrBorderModifier: ViewModifier {
    let role: CuratrShapeRole
    let color: Color
    let weight: CuratrBorderWeight

    @Environment(\.colorScheme) private var appearance
    private var drawing: CuratrDrawing { .neobrutalism(for: appearance) }

    func body(content: Content) -> some View {
        content.overlay {
            CuratrBorderStroke(
                shape: CuratrRoleShape(corner: drawing.corner(for: role)),
                color: color,
                width: weight.width(in: drawing)
            )
        }
    }
}

private struct CuratrLiteralBorderModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    let color: Color
    let weight: CuratrBorderWeight

    @Environment(\.colorScheme) private var appearance
    private var drawing: CuratrDrawing { .neobrutalism(for: appearance) }

    func body(content: Content) -> some View {
        content.overlay {
            CuratrBorderStroke(shape: shape, color: color, width: weight.width(in: drawing))
        }
    }
}

/// Curatr's one way of drawing a border: inside its shape, at the width the theme gives. A theme
/// without borders draws nothing, rather than a stroke of zero width, which would draw a hairline.
private struct CuratrBorderStroke<S: InsettableShape>: View {
    let shape: S
    let color: Color
    let width: CGFloat
    var dash: [CGFloat] = []

    var body: some View {
        if width > 0 {
            shape
                .strokeBorder(color, style: StrokeStyle(lineWidth: width, dash: dash))
                .allowsHitTesting(false)
        }
    }
}

private struct CuratrElevationModifier: ViewModifier {
    let elevation: CuratrElevation

    @Environment(\.colorScheme) private var appearance
    private var drawing: CuratrDrawing { .neobrutalism(for: appearance) }

    func body(content: Content) -> some View {
        if let shadow = elevation.shadow(in: drawing) {
            content
                .compositingGroup()
                .shadow(color: shadow.color, radius: shadow.radius, x: shadow.x, y: shadow.y)
        } else {
            content
        }
    }
}

/// Whether a shape casts a shadow. Curatr's rule, the same on every screen: **only a context menu
/// does**, a hard black one, as it's the one thing that sits over everything. A control you can
/// press casts none, pressed or not: a press shrinks it in place (`CuratrPress`, #276). Nor does a
/// card that only holds things, a picture, or what floats over the screen (a dialog, a card over a
/// map). The cases still say what each shape is, for that rule.
enum CuratrElevation {
    case flat
    case pressable
    case floating
    /// A context menu or long-press menu over the screen: the one thing that casts a shadow.
    case menu

    /// The shadow this elevation casts in `drawing`; `nil` for none.
    func shadow(in drawing: CuratrDrawing) -> CuratrShadow? {
        switch self {
        case .flat, .pressable, .floating: nil
        case .menu: drawing.menuShadow
        }
    }
}

private struct CuratrContentShapeModifier: ViewModifier {
    let role: CuratrShapeRole

    @Environment(\.colorScheme) private var appearance
    private var drawing: CuratrDrawing { .neobrutalism(for: appearance) }

    func body(content: Content) -> some View {
        content.contentShape(CuratrRoleShape(corner: drawing.corner(for: role)))
    }
}
