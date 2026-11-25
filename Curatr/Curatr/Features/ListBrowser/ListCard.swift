import SwiftUI

/// The two-column grid of List cards that home and the List browser both show.
struct ListGrid: View {
    let lists: [ListSummary]
    let onEdit: (ListSummary) -> Void
    let onShare: (ListSummary) -> Void
    let onDelete: (ListSummary) -> Void

    var body: some View {
        ListGridLayout {
            ForEach(lists) { list in
                ListCard(
                    list: list,
                    onEdit: { onEdit(list) },
                    onShare: { onShare(list) },
                    onDelete: { onDelete(list) }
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
        ListGridLayout {
            ForEach(watchedLists) { watched in
                switch watched {
                case let .available(list):
                    ListCard(list: list, onEdit: {}, onShare: {}, onDelete: {}, onLeave: { onLeave(list) })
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

/// The two-column grid every set of List cards sits in — home, the List browser, a Profile. A row is
/// as tall as its tallest card, and every card in it stretches to match.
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
                .foregroundStyle(CuratrColor.secondaryText)
                .frame(height: 40)
            Spacer(minLength: CuratrSpacing.medium)
            Text(name)
                .curatrText(.rowTitle, color: CuratrColor.secondaryText)
                .lineLimit(2)
            Text("No longer available")
                .curatrText(.caption)
            Button("Dismiss", action: onDismiss)
                .curatrText(.control)
                .buttonStyle(.curatr)
                .padding(.top, CuratrSpacing.xs)
        }
        .padding(CuratrSpacing.cardPadding)
        .frame(maxWidth: .infinity, minHeight: ListCardFace.height, maxHeight: .infinity, alignment: .topLeading)
        // Not raised: it can't be opened, only dismissed.
        .curatrShape(.card, fill: CuratrColor.tintedSurface, border: CuratrColor.secondaryText, dash: [5, 4])
    }
}

/// One List in a two-column grid (home and the List browser alike). Tapping the card opens its
/// Entries; long-pressing it opens a `CuratrMenu` by the card. The menu leads with Add Entry
/// wherever the Account can add to the List, which opens the List with Add Entry over it
/// (`addEntryToList`). One the Account owns then offers Edit List, Share List and Delete List. A
/// Watched List says so, and offers none of those three — they're the owner's alone — only giving
/// it up: Leave List, or Stop Watching (`ListAccess.listActions`). VoiceOver reaches the same
/// actions from the card's actions rotor.
struct ListCard: View {
    let list: ListSummary
    let onEdit: () -> Void
    let onShare: () -> Void
    let onDelete: () -> Void
    var onLeave: () -> Void = {}

    @Environment(\.addEntryToList) private var addEntryToList

    var body: some View {
        NavigationLink(value: list) {
            ListCardFace(
                details: list.details,
                badge: badge
            )
        }
        .buttonStyle(.curatr)
        .curatrLongPressMenu(items: addEntryItem + list.access.listActions.map { action in
            CuratrMenuItem(action) {
                switch action {
                case .edit: onEdit()
                case .share: onShare()
                case .delete: onDelete()
                case .depart: onLeave()
                }
            }
        })
    }

    private var addEntryItem: [CuratrMenuItem] {
        guard list.access.canEditEntries, let addEntryToList else { return [] }
        return [CuratrMenuItem("Add Entry", systemImage: "plus") { addEntryToList(list) }]
    }
}

extension CuratrMenuItem {
    /// A List action's row, the same in a card's menu and on the List's own screen.
    init(_ listAction: ListAction, action: @escaping () -> Void) {
        switch listAction {
        case .edit: self.init("Edit List", systemImage: "pencil", action: action)
        case .share: self.init("Share List", systemImage: "person.badge.plus", action: action)
        case .delete: self.init("Delete List", systemImage: "trash", role: .destructive, action: action)
        case let .depart(departure):
            self.init(departure.title, systemImage: departure.systemImage, role: .destructive, action: action)
        }
    }
}

private extension ListCard {
    var badge: ListCardFace.Badge? {
        if case let .watching(permission, _) = list.access { .watching(permission) } else { nil }
    }
}

/// What a List's card looks like wherever it appears — home, the List browser, a Profile — in the
/// List's own card and font colours, so each List reads at a glance as itself: a symbol sits in
/// the font colour at the top, and a photo fills most of the card, matted in the card colour.
/// The theme's colours unless its owner picked otherwise (`ListColorPair`). What tapping it does is
/// the caller's.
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

    /// Every card's height, unless its text — or a taller card beside it — needs more.
    static let height: CGFloat = 140
    /// The band of card colour around a photo, matting it like a print in a frame.
    private static let matWidth: CGFloat = 8
    /// A symbol's sticker in the card's top corner.
    private static let stickerSide: CGFloat = 48
    /// A photo's height, the same on every card whatever the text under it. The text shrinks to
    /// fit what's left (`fittedLabels`), so the photo never has to.
    private static let photoHeight: CGFloat = 80
    /// The sizes a photo card's text steps down through, largest first, until it fits.
    private static let labelScales: [CGFloat] = [1, 0.875, 0.75]

    var body: some View {
        Group {
            if case .photo = details.icon {
                mattedPhotoLayout
            } else {
                symbolLayout
            }
        }
        .frame(maxWidth: .infinity, minHeight: Self.height, maxHeight: .infinity, alignment: .topLeading)
        .overlay(alignment: .topTrailing) {
            if let badge {
                badgeImage(badge)
            }
        }
        .curatrShape(.card, fill: background, elevation: .pressable)
        .curatrContentShape(.card)
    }

    /// A symbol, or no icon at all — the name and description then take the card alone.
    private var symbolLayout: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.xs) {
            if case let .symbol(name) = details.icon {
                ListSymbolStickerView(symbol: name, colorPair: details.colorPair, side: Self.stickerSide)
                    // Purely decorative (CONTEXT.md): the card already reads as the List's name.
                    .accessibilityHidden(true)
            }
            Spacer(minLength: CuratrSpacing.medium)
            labels()
        }
        .padding(CuratrSpacing.cardPadding)
    }

    /// The photo across the top at a fixed height, inset by the mat; the labels sit at the bottom
    /// as on any other card, in whatever height the photo leaves. The card asks for no more than
    /// its height, so it's the text that gives way — though it still stretches to a taller row.
    private var mattedPhotoLayout: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.xs) {
            Color.clear
                .frame(height: Self.photoHeight)
                .overlay { ListIconView(icon: details.icon) }
                .curatrShape(.nested(in: .card, by: Self.matWidth))
            fittedLabels
                .frame(maxHeight: .infinity, alignment: .bottomLeading)
                .padding(.horizontal, CuratrSpacing.cardPadding - Self.matWidth)
                .padding(.bottom, CuratrSpacing.xs)
        }
        .padding(Self.matWidth)
        .frame(minHeight: Self.height, idealHeight: Self.height, maxHeight: .infinity)
    }

    /// The labels at the largest size that fits, then — still too tall — the smallest with the
    /// name on one line, truncated.
    private var fittedLabels: some View {
        ViewThatFits(in: .vertical) {
            ForEach(Self.labelScales, id: \.self) { scale in
                labels(scale: scale)
            }
            labels(scale: Self.labelScales.last ?? 1, nameLineLimit: 1)
        }
    }

    private func labels(scale: CGFloat = 1, nameLineLimit: Int = 2) -> some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.xs * scale) {
            Text(details.name)
                .curatrText(.rowTitle, color: foreground, scale: scale)
                .lineLimit(nameLineLimit)
                .multilineTextAlignment(.leading)
                .curatrTextOutline(width: CuratrPage.cardTextOutlineWidth, isOn: outlinesText)
            if !details.description.isEmpty {
                Text(details.description)
                    .curatrText(.caption, color: supportingForeground, scale: scale)
                    .lineLimit(1)
                    .curatrTextOutline(width: CuratrPage.cardTextOutlineWidth, isOn: outlinesText)
            }
            if let caption {
                Group {
                    if let systemImage = caption.systemImage {
                        Label(caption.text, systemImage: systemImage)
                    } else {
                        Text(caption.text)
                    }
                }
                .curatrText(.caption, color: supportingForeground, scale: scale)
                .lineLimit(1)
                .curatrTextOutline(width: CuratrPage.cardTextOutlineWidth, isOn: outlinesText)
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
                    Color.clear.curatrShape(.indicator, fill: background)
                }
            }
            .padding(isOverPhoto ? Self.matWidth + CuratrSpacing.small : CuratrSpacing.cardPadding)
            .accessibilityLabel(badge.accessibilityLabel)
    }

    private var foreground: Color { details.colorPair.drawnFont }

    /// Outlined as the List's own screen outlines it (`CuratrPage.outlinesText`), more thinly.
    private var outlinesText: Bool { details.colorPair.page.outlinesText }

    /// The description and caption: the font colour, softened, unless outlined, which would show
    /// through softened text and muddy it.
    private var supportingForeground: Color { outlinesText ? foreground : foreground.opacity(0.75) }

    private var background: Color { details.colorPair.drawnCard }
}
