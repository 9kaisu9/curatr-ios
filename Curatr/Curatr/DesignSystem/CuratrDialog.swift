import SwiftUI

/// One button in a `CuratrDialog` or `CuratrActionSheet`, declared the way a native alert's
/// buttons are: a title, a role, and what tapping it does.
struct CuratrDialogAction {
    enum Role {
        /// An ordinary choice: an outline pill.
        case normal
        /// The one action the dialog is for: a filled black pill.
        case primary
        /// One that destroys something: a filled red pill on a dialog, red text on an action sheet.
        case destructive
        /// Backing out, changing nothing: an outline pill, last on a dialog and set apart on an
        /// action sheet. What tapping outside an action sheet does, too.
        case cancel
    }

    let title: String
    let role: Role
    let action: () -> Void

    init(_ title: String, role: Role = .normal, action: @escaping () -> Void) {
        self.title = title
        self.role = role
        self.action = action
    }

    static func cancel(_ title: String = "Cancel", action: @escaping () -> Void = {}) -> CuratrDialogAction {
        CuratrDialogAction(title, role: .cancel, action: action)
    }
}

/// How a `CuratrDialog` lays out its actions: in the order given, any Cancel last. Like a native
/// alert, a dialog is answered only by one of them — its scrim does nothing — so a destructive
/// confirmation is never dismissed by a stray tap.
struct CuratrDialogLayout {
    let actions: [CuratrDialogAction]

    init(actions: [CuratrDialogAction]) {
        self.actions = actions.filter { $0.role != .cancel } + actions.filter { $0.role == .cancel }
    }

    var cancel: CuratrDialogAction? {
        actions.last { $0.role == .cancel }
    }
}

/// How a `CuratrActionSheet` lays out its actions: every choice in the order given, then Cancel in
/// a pill of its own — the sheet's own, if it declared one, or a plain "Cancel" if not, as a
/// native confirmation dialog adds.
struct CuratrActionSheetLayout {
    let choices: [CuratrDialogAction]
    let cancel: CuratrDialogAction

    init(actions: [CuratrDialogAction]) {
        choices = actions.filter { $0.role != .cancel }
        cancel = actions.last { $0.role == .cancel } ?? .cancel()
    }
}

extension View {
    /// A `CuratrDialog` in place of `.alert` (ADR-0012): a centred bordered card over a dimmed
    /// scrim, with `title`, `message` and stacked full-width pills for `actions`. A tapped action
    /// runs once the dialog has gone, so one that presents something of its own can.
    func curatrDialog(
        _ title: String,
        isPresented: Binding<Bool>,
        message: String? = nil,
        actions: [CuratrDialogAction]
    ) -> some View {
        modifier(CuratrDialogPresenter(isPresented: isPresented) { finish in
            CuratrDialogCard(title: title, message: message, layout: CuratrDialogLayout(actions: actions), finish: finish)
        })
    }

    /// The commonest dialog: something went wrong, said in `message` while it's set, with OK to
    /// clear it.
    func curatrErrorDialog(_ title: String, message: Binding<String?>) -> some View {
        curatrDialog(
            title,
            isPresented: Binding(get: { message.wrappedValue != nil }, set: { if !$0 { message.wrappedValue = nil } }),
            message: message.wrappedValue,
            actions: [.cancel("OK")]
        )
    }

    /// A `CuratrActionSheet` in place of `confirmationDialog` (ADR-0012): a card at the bottom of
    /// the screen with a pill per choice, and Cancel apart below it. Tapping outside cancels.
    func curatrActionSheet(
        _ title: String?,
        isPresented: Binding<Bool>,
        message: String? = nil,
        actions: [CuratrDialogAction]
    ) -> some View {
        modifier(CuratrDialogPresenter(isPresented: isPresented) { finish in
            CuratrActionSheetCard(
                title: title, message: message, layout: CuratrActionSheetLayout(actions: actions), finish: finish
            )
        })
    }

    /// A `CuratrActionSheet` about `item` while it's set, worded from it — and from the last item it
    /// showed while it closes, so clearing `item` as it goes doesn't empty it on the way out.
    func curatrActionSheet<Item>(
        presenting item: Binding<Item?>,
        title: @escaping (Item) -> String,
        message: @escaping (Item) -> String? = { _ in nil },
        actions: @escaping (Item) -> [CuratrDialogAction]
    ) -> some View {
        modifier(PresentingActionSheet(item: item, title: title, message: message, actions: actions))
    }
}

private struct PresentingActionSheet<Item>: ViewModifier {
    @Binding var item: Item?
    let title: (Item) -> String
    let message: (Item) -> String?
    let actions: (Item) -> [CuratrDialogAction]

    /// The item last shown, for the sheet's way out once `item` is cleared.
    @State private var lastShown: Item?

    func body(content: Content) -> some View {
        let shown = item ?? lastShown
        content
            .onChange(of: item != nil, initial: true) { _, isSet in
                if isSet { lastShown = item }
            }
            .curatrActionSheet(
                shown.map(title),
                isPresented: Binding(get: { item != nil }, set: { if !$0 { item = nil } }),
                message: shown.flatMap(message),
                actions: shown.map(actions) ?? []
            )
    }
}

/// Presents a dialog's card in `curatrOverlay`, and holds the action tapped until the card has
/// animated away and the overlay has gone — only then is it run.
private struct CuratrDialogPresenter<Card: View>: ViewModifier {
    @Binding var isPresented: Bool
    /// The card, handed what to call with the chosen action once it has animated out.
    @ViewBuilder let card: (_ finish: @escaping (CuratrDialogAction?) -> Void) -> Card

    @State private var chosen: (() -> Void)?

    func body(content: Content) -> some View {
        content
            .curatrOverlay(isPresented: $isPresented, onDismiss: runChosen) {
                card { action in
                    chosen = action?.action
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

/// The dimmed scrim behind both kinds of dialog, fading as the card animates in or out
/// (`isShown`). It blocks everything behind it; a tap on it calls `onTap`, if there is one.
private struct CuratrScrim<Card: View>: View {
    let isShown: Bool
    let onTap: (() -> Void)?
    @ViewBuilder let card: Card

    var body: some View {
        ZStack {
            CuratrColor.black.opacity(isShown ? 0.35 : 0)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture { onTap?() }
                .accessibilityHidden(true)
            card
        }
    }
}

/// Both dialogs' entrance spring, and their exit: animated out first, then what was chosen reported.
@MainActor
private enum DialogAnimation {
    static let spring = Animation.spring(response: 0.3, dampingFraction: 0.85)

    static func dismiss(
        _ isShown: Binding<Bool>,
        then finish: @escaping (CuratrDialogAction?) -> Void,
        with action: CuratrDialogAction?
    ) {
        HighFrameRate.request(for: 0.25)
        withAnimation(.easeOut(duration: 0.18)) {
            isShown.wrappedValue = false
        } completion: {
            finish(action)
        }
    }
}

/// A `CuratrDialog`'s card: centred, white, bordered, holding the title, the message and a pill
/// per action. Scrolls if large type makes it taller than the screen.
private struct CuratrDialogCard: View {
    let title: String
    let message: String?
    let layout: CuratrDialogLayout
    let finish: (CuratrDialogAction?) -> Void

    @State private var isShown = false

    var body: some View {
        CuratrScrim(isShown: isShown, onTap: nil) {
            ViewThatFits(in: .vertical) {
                content
                ScrollView { content }
            }
            .background(CuratrColor.white)
            .overlay(RoundedRectangle(cornerRadius: CuratrRadius.large).stroke(CuratrColor.border, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: CuratrRadius.large))
            .padding(.horizontal, CuratrSpacing.section)
            .padding(.vertical, CuratrSpacing.section)
            .scaleEffect(isShown ? 1 : 0.92)
            .opacity(isShown ? 1 : 0)
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
        }
        .onAppear { withAnimation(DialogAnimation.spring) { isShown = true } }
        .accessibilityAction(.escape) { if let cancel = layout.cancel { choose(cancel) } }
    }

    private var content: some View {
        VStack(spacing: CuratrSpacing.large) {
            VStack(spacing: CuratrSpacing.small) {
                Text(title)
                    .curatrText(.modalTitle)
                    .accessibilityAddTraits(.isHeader)
                if let message, !message.isEmpty {
                    Text(message)
                        .curatrText(.secondary)
                }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            VStack(spacing: CuratrSpacing.small) {
                ForEach(Array(layout.actions.enumerated()), id: \.offset) { _, action in
                    CuratrDialogPill(action: action, destructiveStyle: .filled) { choose(action) }
                }
            }
        }
        .padding(CuratrSpacing.large)
    }

    private func choose(_ action: CuratrDialogAction?) {
        DialogAnimation.dismiss($isShown, then: finish, with: action)
    }
}

/// A `CuratrActionSheet`'s card: at the foot of the screen, white and bordered, an optional title
/// and message over a pill per choice, with Cancel in a pill of its own below. Any tap outside it
/// is Cancel.
private struct CuratrActionSheetCard: View {
    let title: String?
    let message: String?
    let layout: CuratrActionSheetLayout
    let finish: (CuratrDialogAction?) -> Void

    @State private var isShown = false

    var body: some View {
        CuratrScrim(isShown: isShown, onTap: { choose(layout.cancel) }) {
            VStack(spacing: CuratrSpacing.small) {
                Spacer(minLength: CuratrSpacing.section)
                ViewThatFits(in: .vertical) {
                    choices
                    ScrollView { choices }
                }
                .background(CuratrColor.white)
                .overlay(RoundedRectangle(cornerRadius: CuratrRadius.large).stroke(CuratrColor.border, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: CuratrRadius.large))
                    CuratrDialogPill(action: layout.cancel, destructiveStyle: .text) { choose(layout.cancel) }
                    .padding(.top, CuratrSpacing.xs)
            }
            .padding(.horizontal, CuratrSpacing.large)
            .padding(.bottom, CuratrSpacing.small)
            .offset(y: isShown ? 0 : 400)
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isModal)
        }
        .onAppear { withAnimation(DialogAnimation.spring) { isShown = true } }
        .accessibilityAction(.escape) { choose(layout.cancel) }
    }

    private var choices: some View {
        VStack(spacing: CuratrSpacing.small) {
            if title != nil || message?.isEmpty == false {
                VStack(spacing: CuratrSpacing.xs) {
                    if let title {
                        Text(title)
                            .curatrText(.rowTitle)
                            .accessibilityAddTraits(.isHeader)
                    }
                    if let message, !message.isEmpty {
                        Text(message)
                            .curatrText(.secondary)
                    }
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.bottom, CuratrSpacing.xs)
            }
            ForEach(Array(layout.choices.enumerated()), id: \.offset) { _, action in
                CuratrDialogPill(action: action, destructiveStyle: .text) { choose(action) }
            }
        }
        .padding(CuratrSpacing.cardPadding)
    }

    private func choose(_ action: CuratrDialogAction) {
        DialogAnimation.dismiss($isShown, then: finish, with: action)
    }
}

/// A full-width pill for one dialog action, styled by its role.
private struct CuratrDialogPill: View {
    enum DestructiveStyle {
        /// Filled red with white text: a dialog's confirmation of something destructive.
        case filled
        /// An outline pill with red text: one choice among several on an action sheet.
        case text
    }

    let action: CuratrDialogAction
    let destructiveStyle: DestructiveStyle
    let onTap: () -> Void
    // PROTOTYPE (#231)
    @AppStorage(AddColorLook.storageKey) private var look: AddColorLook = .today

    var body: some View {
        Button(action: onTap) {
            Text(action.title)
                .curatrText(.button, color: foreground)
                .multilineTextAlignment(.center)
                .padding(.horizontal, CuratrSpacing.large)
                .padding(.vertical, CuratrSpacing.small)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(background)
                .overlay(Capsule().stroke(border, lineWidth: 1))
                .clipShape(Capsule())
        }
        .buttonStyle(.curatr)
        // Tells a dialog's "Delete Entry" from the page's own, behind it.
        .accessibilityIdentifier("CuratrDialogAction")
    }

    private var isFilledDestructive: Bool {
        action.role == .destructive && destructiveStyle == .filled
    }

    private var foreground: Color {
        switch action.role {
        case .primary: look.mainText
        case .destructive: isFilledDestructive ? CuratrColor.white : CuratrColor.error
        case .normal, .cancel: CuratrColor.black
        }
    }

    private var background: Color {
        switch action.role {
        case .primary: look.mainFill
        case .destructive: isFilledDestructive ? CuratrColor.error : CuratrColor.white
        case .normal, .cancel: CuratrColor.white
        }
    }

    private var border: Color {
        isFilledDestructive ? CuratrColor.error : CuratrColor.border
    }
}

#Preview("Dialog") {
    @Previewable @State var isPresented = true
    CuratrPillButton(title: "Show") { isPresented = true }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(CuratrColor.background)
        .curatrDialog(
            "Delete this Entry?",
            isPresented: $isPresented,
            message: "It will be removed from this List.",
            actions: [CuratrDialogAction("Delete Entry", role: .destructive) {}, .cancel()]
        )
}

#Preview("Action sheet") {
    @Previewable @State var isPresented = true
    CuratrPillButton(title: "Show") { isPresented = true }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(CuratrColor.background)
        .curatrActionSheet(
            "Choose an Image",
            isPresented: $isPresented,
            actions: [
                CuratrDialogAction("Take Photo") {},
                CuratrDialogAction("Choose from Library") {},
                CuratrDialogAction("Delete List", role: .destructive) {},
                .cancel(),
            ]
        )
}
