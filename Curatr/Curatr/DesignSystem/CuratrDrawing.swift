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

/// A theme's shadow. Drawn the same on everything at one `CuratrElevation`.
struct CuratrShadow: Equatable {
    var color: Color
    var radius: CGFloat
    var x: CGFloat
    var y: CGFloat

    /// No shadow, as a value, so going from none to one animates.
    static let none = CuratrShadow(color: .clear, radius: 0, x: 0, y: 0)
}

/// What a tappable control does while a finger is on it, beside the haptic every theme keeps.
struct CuratrPress: Equatable {
    var scale: CGFloat
    var offset: CGSize = .zero
    /// Whether a pressed control's shadow goes while it's down, so `offset` sinks it into where the
    /// shadow was.
    var sinksIntoShadow: Bool = false
    /// Whether a control casts its shadow only while pressed, `offset` lifting it off where the
    /// shadow falls — and what floats over the screen casts none.
    var popsOut: Bool = false
    /// In a theme whose press pops out, the scale of a pressed control with no shadow to pop onto,
    /// which shrinks instead.
    var shrinkScale: CGFloat = 1
    /// How opaque it is while pressed; a theme that neither shrinks nor moves a control fades it.
    var opacity: CGFloat = 1
    var animation: Animation = .spring(response: 0.25, dampingFraction: 0.6)
}

/// How a theme draws controls: their corners, their border, their shadow and their press. Only how
/// they're drawn, never layout: spacing, sizes and where controls sit stay outside the theme, and
/// no role changes a control's size.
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
    /// The shadow on what you can press (`CuratrElevation.pressable`); `nil` draws none.
    var shadow: CuratrShadow?
    /// The shadow on what floats over the screen (`CuratrElevation.floating`); `nil` draws `shadow`.
    var floatingShadow: CuratrShadow? = nil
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

    /// Curatr's look as it has always been, in light and dark alike.
    static let today = CuratrDrawing(
        card: .radius(25),
        panel: .radius(21),
        pill: .capsule,
        field: .capsule,
        iconButton: .circle,
        checkbox: .radius(6),
        image: .radius(14),
        indicator: .capsule,
        sheetRadius: 25,
        // A 1pt stroke on the shape's edge, half of it clipped away, as most borders always were.
        borderWidth: 0.5,
        // As much inside the shape as the thick borders of chosen things always showed there.
        selectedBorderWidth: 1.5,
        shadow: nil,
        press: CuratrPress(scale: 0.96)
    )
}

#if DEBUG
extension CuratrDrawing {
    /// Nothing like today: square corners, a thick border and a hard shadow, so a control that
    /// ignores the theme stands out. Launch with `-curatrStressTheme YES` to draw the whole app in
    /// it. DEBUG only; the real themes are `ThemeChoice`'s.
    static let stress = CuratrDrawing(
        card: .radius(0),
        panel: .radius(0),
        pill: .radius(0),
        field: .radius(0),
        iconButton: .radius(0),
        checkbox: .radius(0),
        image: .radius(0),
        indicator: .radius(0),
        sheetRadius: 0,
        borderWidth: 3,
        selectedBorderWidth: 5,
        shadow: CuratrShadow(color: .red, radius: 0, x: 4, y: 4),
        press: CuratrPress(scale: 1, offset: CGSize(width: 3, height: 3), animation: .linear(duration: 0.04))
    )
}

/// Draws the app in `CuratrDrawing.stress` when launched with `-curatrStressTheme YES`.
struct CuratrStressThemeModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.curatrThemeChoice) private var choice

    func body(content: Content) -> some View {
        if UserDefaults.standard.bool(forKey: "curatrStressTheme") {
            content.environment(
                \.curatrThemeOverride,
                CuratrTheme.resolved(for: colorScheme, choice: choice, override: nil).drawn(.stress)
            )
        } else {
            content
        }
    }
}
#endif

// MARK: Drawing in the theme

extension EnvironmentValues {
    /// A theme for a view and everything under it, in place of the one for its appearance.
    @Entry var curatrThemeOverride: CuratrTheme? = nil
}

/// The theme a view is drawn in, so the view redraws the moment its appearance or its theme changes.
@propertyWrapper
struct CuratrThemed: DynamicProperty {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.curatrThemeChoice) private var choice
    @Environment(\.curatrThemeOverride) private var override

    var wrappedValue: CuratrTheme {
        .resolved(for: colorScheme, choice: choice, override: override)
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
    /// `elevation` says whether it casts the theme's shadow, by Curatr's rule (`CuratrElevation`).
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

    /// Casts the theme's shadow for `elevation`. A pressable control casts none while disabled, nor
    /// while pressed in a theme whose press sinks into it. Flattened first, or SwiftUI shadows each
    /// layer and an unclipped border gets a doubled outline.
    func curatrElevation(_ elevation: CuratrElevation) -> some View {
        modifier(CuratrElevationModifier(elevation: elevation))
    }

    /// Room around a scroll view's content for its pressables' shadows, and for a control that
    /// pops out when pressed, which a scroll view would otherwise clip. Goes on the content, inside the `ScrollView`.
    func curatrShadowRoom() -> some View {
        modifier(CuratrShadowRoomModifier())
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

    @CuratrThemed private var theme

    func body(content: Content) -> some View {
        let shape = CuratrRoleShape(corner: theme.drawing.corner(for: role))
        content
            .background(fill ?? .clear)
            .clipShape(shape)
            .overlay {
                if let border {
                    CuratrBorderStroke(shape: shape, color: border, width: weight.width(in: theme.drawing), dash: dash)
                }
            }
    }
}

private struct CuratrBorderModifier: ViewModifier {
    let role: CuratrShapeRole
    let color: Color
    let weight: CuratrBorderWeight

    @CuratrThemed private var theme

    func body(content: Content) -> some View {
        content.overlay {
            CuratrBorderStroke(
                shape: CuratrRoleShape(corner: theme.drawing.corner(for: role)),
                color: color,
                width: weight.width(in: theme.drawing)
            )
        }
    }
}

private struct CuratrLiteralBorderModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    let color: Color
    let weight: CuratrBorderWeight

    @CuratrThemed private var theme

    func body(content: Content) -> some View {
        content.overlay {
            CuratrBorderStroke(shape: shape, color: color, width: weight.width(in: theme.drawing))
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

    @CuratrThemed private var theme
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.curatrIsPressed) private var isPressed

    func body(content: Content) -> some View {
        let shadow = shadow ?? .none
        content
            // A press is this control's: a pressable inside it (a chip on a List card) keeps its own.
            .environment(\.curatrIsPressed, false)
            .compositingGroup()
            // Always a `.shadow`, `.none` when there's none, so a press changes a value rather than
            // the view's structure, and animates.
            .shadow(color: shadow.color, radius: shadow.radius, x: shadow.x, y: shadow.y)
            .preference(
                key: CuratrCastsPressShadowKey.self,
                value: elevation == .pressable && isEnabled && theme.drawing.shadow != nil
            )
    }

    private var shadow: CuratrShadow? {
        let drawing = theme.drawing
        switch elevation {
        case .flat:
            return nil
        case .pressable:
            guard isEnabled else { return nil }
            if drawing.press.popsOut { return isPressed ? drawing.shadow : nil }
            guard !(isPressed && drawing.press.sinksIntoShadow) else { return nil }
            return drawing.shadow
        case .floating:
            if drawing.press.popsOut { return nil }
            return drawing.floatingShadow ?? drawing.shadow
        case .menu:
            return drawing.floatingShadow ?? drawing.shadow
        }
    }
}

private struct CuratrShadowRoomModifier: ViewModifier {
    @CuratrThemed private var theme

    func body(content: Content) -> some View {
        let shadow = theme.drawing.shadow ?? .none
        let press = theme.drawing.press
        // A control that pops out moves by the press's offset, up and to the left.
        let lift = press.popsOut ? press.offset : .zero
        content
            .padding(.top, max(0, -lift.height))
            .padding(.leading, max(0, -lift.width))
            .padding(.bottom, max(0, shadow.y) + shadow.radius)
            .padding(.trailing, max(0, shadow.x) + shadow.radius)
    }
}

/// Whether a shape casts a shadow. Curatr's rule, the same on every screen: **a shadow means you
/// can press it.** So a button, a chip, a toggle, a field, an icon button, a checkbox and a List
/// card cast one; a card that only holds things, a panel and a picture don't, whether on the page
/// or inside something raised. What floats over the screen (a menu, a dialog, a card over a map)
/// casts a deeper one, as it sits higher still. In a theme whose press pops out
/// (`CuratrPress.popsOut`), a pressable shows its shadow only while it's pressed, and of what
/// floats only a menu keeps one.
enum CuratrElevation {
    case flat
    case pressable
    case floating
    /// A context menu over the screen: floating, and the one floating thing that always casts a
    /// shadow.
    case menu
}

/// Whether a view's content casts a shadow when pressed (`CuratrElevation.pressable`), for the
/// button around it to lift it onto that shadow rather than shrink it (`CuratrButtonStyle`).
struct CuratrCastsPressShadowKey: PreferenceKey {
    static let defaultValue = false

    static func reduce(value: inout Bool, nextValue: () -> Bool) {
        value = value || nextValue()
    }
}

extension EnvironmentValues {
    /// Whether the `CuratrButtonStyle` around a view is pressed, for its shadow to sink.
    @Entry var curatrIsPressed = false
}

private struct CuratrContentShapeModifier: ViewModifier {
    let role: CuratrShapeRole

    @CuratrThemed private var theme

    func body(content: Content) -> some View {
        content.contentShape(CuratrRoleShape(corner: theme.drawing.corner(for: role)))
    }
}
