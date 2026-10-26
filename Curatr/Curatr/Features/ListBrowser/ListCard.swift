import SwiftUI

/// The two-column grid of List cards that home and the List browser both show.
struct ListGrid: View {
    let lists: [ListSummary]
    let onEdit: (ListSummary) -> Void
    let onShare: (ListSummary) -> Void
    let onDelete: (ListSummary) -> Void

    var body: some View {
        let descriptions = lists.map(\.details.description)
        ListGridLayout {
            ForEach(Array(lists.enumerated()), id: \.element.id) { index, list in
                ListCard(
                    list: list,
                    onEdit: { onEdit(list) },
                    onShare: { onShare(list) },
                    onDelete: { onDelete(list) },
                    holdsDescriptionLine: ListCardFace.holdsDescriptionLine(at: index, among: descriptions)
                )
            }
        }
    }
}

/// The Lists the Account Watches, in the same grid as its own: each a card while it can still be
/// read, or a dead tile once it can't.
struct WatchedListGrid: View {
    let watchedLists: [WatchedList]
    let onDismiss: (ListID) -> Void
    let onLeave: (ListSummary) -> Void

    var body: some View {
        let descriptions = watchedLists.map { watched in
            if case let .available(list) = watched { list.details.description } else { "" }
        }
        ListGridLayout {
            ForEach(Array(watchedLists.enumerated()), id: \.element.id) { index, watched in
                switch watched {
                case let .available(list):
                    ListCard(
                        list: list,
                        onEdit: {},
                        onShare: {},
                        onDelete: {},
                        onLeave: { onLeave(list) },
                        holdsDescriptionLine: ListCardFace.holdsDescriptionLine(at: index, among: descriptions)
                    )
                case let .unavailable(listID, name):
                    DeadListTile(name: name, onDismiss: { onDismiss(listID) })
                }
            }
        }
    }
}

/// "Watching" and its grid, under the Account's own Lists wherever they're shown.
struct WatchingSection: View {
    let watchedLists: [WatchedList]
    let onDismiss: (ListID) -> Void
    let onLeave: (ListSummary) -> Void

    var body: some View {
        if !watchedLists.isEmpty {
            VStack(alignment: .leading, spacing: CuratrSpacing.medium) {
                Text("Watching")
                    .curatrText(.screenTitle)
                WatchedListGrid(watchedLists: watchedLists, onDismiss: onDismiss, onLeave: onLeave)
            }
        }
    }
}

/// The two-column grid every set of List cards sits in — home, the List browser, a Profile.
struct ListGridLayout<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        LazyVGrid(
            columns: [GridItem(.flexible(), spacing: CuratrSpacing.medium), GridItem(.flexible())],
            spacing: CuratrSpacing.medium
        ) {
            content
        }
    }
}

/// A Watched List the Account can no longer reach, until they dismiss it themselves. The wording is
/// the same whatever ended the access — a grant removed, the List set Private, its Share Link
/// regenerated, the List or its owner gone — so it never discloses another Account's moderation
/// status (ADR-0003).
struct DeadListTile: View {
    let name: String
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.xs) {
            Image(systemName: "eye.slash")
                .font(.system(size: 26))
                .foregroundStyle(CuratrColor.gray)
                .frame(height: 40)
            Spacer(minLength: CuratrSpacing.medium)
            Text(name)
                .curatrText(.rowTitle, color: CuratrColor.gray)
                .lineLimit(2)
            Text("No longer available")
                .curatrText(.caption)
            Button("Dismiss", action: onDismiss)
                .curatrText(.control)
                .buttonStyle(.curatr)
                .padding(.top, CuratrSpacing.xs)
        }
        .padding(CuratrSpacing.cardPadding)
        .frame(maxWidth: .infinity, minHeight: ListCardFace.height, alignment: .topLeading)
        .background(CuratrColor.primary)
        .overlay(
            RoundedRectangle(cornerRadius: CuratrRadius.large)
                .stroke(CuratrColor.gray, style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
        )
        .clipShape(RoundedRectangle(cornerRadius: CuratrRadius.large))
    }
}

/// One List in a two-column grid (home and the List browser alike). Tapping the card opens its
/// Entries; long-pressing one the Account owns offers Edit List, Share List and Delete List, in a
/// `CuratrMenu` by the card. A Watched List says so, and offers none of them — all three are the
/// owner's alone — only giving it up: Leave List, or Stop Watching (`ListAccess.departure`).
/// VoiceOver reaches the same actions from the card's actions rotor.
struct ListCard: View {
    let list: ListSummary
    let onEdit: () -> Void
    let onShare: () -> Void
    let onDelete: () -> Void
    var onLeave: () -> Void = {}
    var holdsDescriptionLine = false

    @State private var isShowingActions = false

    var body: some View {
        NavigationLink(value: list) {
            ListCardFace(
                details: list.details,
                badge: badge,
                holdsDescriptionLine: holdsDescriptionLine
            )
        }
        .buttonStyle(.curatr)
        // Off while the menu is up, so the finger lifting after a long-press doesn't open the List too.
        .disabled(isShowingActions)
        // Beside the link's own tap rather than instead of it, which a plain long-press would take.
        .simultaneousGesture(LongPressGesture(minimumDuration: 0.4).onEnded { _ in
            guard !actions.isEmpty else { return }
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            isShowingActions = true
        })
        .curatrMenu(isPresented: $isShowingActions, items: actions)
        .accessibilityActions {
            ForEach(Array(actions.enumerated()), id: \.offset) { _, action in
                Button(action.title, action: action.action)
            }
        }
    }

    private var actions: [CuratrMenuItem] {
        if list.access.isOwner {
            [
                CuratrMenuItem("Edit List", systemImage: "pencil", action: onEdit),
                CuratrMenuItem("Share List", systemImage: "person.badge.plus", action: onShare),
                CuratrMenuItem("Delete List", systemImage: "trash", role: .destructive, action: onDelete),
            ]
        } else if let departure = list.access.departure {
            [CuratrMenuItem(departure.title, systemImage: departure.systemImage, role: .destructive, action: onLeave)]
        } else {
            []
        }
    }
}

private extension ListCard {
    var badge: ListCardFace.Badge? {
        if case let .watching(permission, _) = list.access { .watching(permission) } else { nil }
    }
}

/// What a List's card looks like wherever it appears — home, the List browser, a Profile —
/// coloured by its own icon, so each List reads at a glance as itself: a symbol icon's background
/// becomes the card's, and its symbol colour the text's; a photo fills most of the card, matted in
/// the colour its owner chose for it. No icon keeps the plain white card with black text. What
/// tapping it does is the caller's.
struct ListCardFace: View {
    /// A line under the name saying whose List it is, on a Profile.
    struct Caption {
        let text: String
        var systemImage: String?
    }

    /// An icon alone in the card's top-right corner, saying how the List is reached.
    struct Badge {
        let systemImage: String
        let accessibilityLabel: String

        /// A Watched List's: an eye for one the Account can only view, a pencil for one it can add
        /// to and change — so someone holding both kinds of grant can tell their Lists apart.
        static func watching(_ permission: Permission) -> Badge {
            switch permission {
            case .view: Badge(systemImage: "eye", accessibilityLabel: "Watching")
            case .edit: Badge(systemImage: "square.and.pencil", accessibilityLabel: "Watching, can edit")
            }
        }
    }

    let details: ListDetails
    var caption: Caption?
    var badge: Badge?
    /// Keeps a blank description line under the name when this List has none — for a card whose
    /// row partner has one, so the two names line up (`holdsDescriptionLine(at:among:)`).
    var holdsDescriptionLine = false

    /// Whether the card at `index` in a two-column grid should hold its description line open: only
    /// when the other card in its row has a description. Two cards without one leave no gap.
    static func holdsDescriptionLine(at index: Int, among descriptions: [String]) -> Bool {
        let partner = index.isMultiple(of: 2) ? index + 1 : index - 1
        return descriptions.indices.contains(partner) && !descriptions[partner].isEmpty
    }

    /// Every card's height, so a row of them lines up whatever each one holds.
    static let height: CGFloat = 140
    /// The band of card colour around a photo, matting it like a print in a frame.
    private static let matWidth: CGFloat = 8

    var body: some View {
        Group {
            if case .photo = details.icon {
                mattedPhotoLayout
            } else {
                symbolLayout
            }
        }
        .frame(maxWidth: .infinity, minHeight: Self.height, alignment: .topLeading)
        .overlay(alignment: .topTrailing) {
            if let badge {
                badgeImage(badge)
            }
        }
        .background(background)
        .overlay(RoundedRectangle(cornerRadius: CuratrRadius.large).stroke(CuratrColor.border, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: CuratrRadius.large))
        .contentShape(RoundedRectangle(cornerRadius: CuratrRadius.large))
    }

    /// A symbol, or no icon at all — the name and description then take the card alone.
    private var symbolLayout: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.xs) {
            if case let .symbol(name, _, _) = details.icon {
                Image(systemName: name)
                    .font(.system(size: 30))
                    .foregroundStyle(foreground)
                    .frame(height: 40)
            }
            Spacer(minLength: CuratrSpacing.medium)
            labels
        }
        .padding(CuratrSpacing.cardPadding)
    }

    /// The photo fills everything the labels leave, inset by the mat on every side. Held to the
    /// card's height so the photo, not the card, gives way to a long name.
    private var mattedPhotoLayout: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            Color.clear
                .overlay { ListIconView(icon: details.icon) }
                .overlay(photoShape.stroke(CuratrColor.border, lineWidth: 1))
                .clipShape(photoShape)
            labels
                .padding(.horizontal, CuratrSpacing.cardPadding - Self.matWidth)
                .padding(.bottom, CuratrSpacing.cardPadding - Self.matWidth)
        }
        .padding(Self.matWidth)
        .frame(height: Self.height)
    }

    private var photoShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: CuratrRadius.large - Self.matWidth)
    }

    private var labels: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.xs) {
            Text(details.name)
                .curatrText(.rowTitle, color: foreground)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            if !details.description.isEmpty || holdsDescriptionLine {
                Text(details.description.isEmpty ? " " : details.description)
                    .curatrText(.caption, color: foreground.opacity(0.75))
                    .lineLimit(1)
                    .accessibilityHidden(details.description.isEmpty)
            }
            if let caption {
                Group {
                    if let systemImage = caption.systemImage {
                        Label(caption.text, systemImage: systemImage)
                    } else {
                        Text(caption.text)
                    }
                }
                .curatrText(.caption, color: foreground.opacity(0.75))
                .lineLimit(1)
            }
        }
    }

    /// Over a photo the badge sits on a disc of the card colour, so it reads against any picture.
    private func badgeImage(_ badge: Badge) -> some View {
        let isOverPhoto = details.icon?.photoID != nil
        return Image(systemName: badge.systemImage)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(foreground)
            .padding(isOverPhoto ? CuratrSpacing.small : 0)
            .background {
                if isOverPhoto {
                    Circle().fill(background).overlay(Circle().stroke(CuratrColor.border, lineWidth: 1))
                }
            }
            .padding(isOverPhoto ? Self.matWidth + CuratrSpacing.small : CuratrSpacing.cardPadding)
            .accessibilityLabel(badge.accessibilityLabel)
    }

    /// A symbol's own colour; over a photo's mat, black — or white on a black card.
    private var foreground: Color {
        switch details.icon {
        case let .symbol(_, iconColor, _): iconColor.color
        case .photo(_, .black): CuratrColor.white
        case .photo, .none: CuratrColor.black
        }
    }

    private var background: Color {
        details.icon?.backgroundColor.color ?? CuratrColor.white
    }
}
