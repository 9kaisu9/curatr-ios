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
        .frame(maxWidth: .infinity, minHeight: 140, alignment: .topLeading)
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

    @State private var isShowingActions = false

    var body: some View {
        NavigationLink(value: list) {
            ListCardFace(
                details: list.details,
                badge: badge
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
/// coloured by its own icon: a symbol icon's background becomes the card's, and its symbol colour
/// the text's, so each List reads at a glance as itself. A photo icon, or none, keeps the plain
/// white card with black text. What tapping it does is the caller's.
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

    var body: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.xs) {
            iconArea
            Spacer(minLength: CuratrSpacing.medium)
            Text(details.name)
                .curatrText(.rowTitle, color: foreground)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            if !details.description.isEmpty {
                Text(details.description)
                    .curatrText(.caption, color: foreground.opacity(0.75))
                    .lineLimit(1)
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
        .padding(CuratrSpacing.cardPadding)
        .frame(maxWidth: .infinity, minHeight: 140, alignment: .topLeading)
        .overlay(alignment: .topTrailing) {
            if let badge {
                Image(systemName: badge.systemImage)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(foreground)
                    .padding(CuratrSpacing.cardPadding)
                    .accessibilityLabel(badge.accessibilityLabel)
            }
        }
        .background(background)
        .overlay(RoundedRectangle(cornerRadius: CuratrRadius.large).stroke(CuratrColor.border, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: CuratrRadius.large))
        .contentShape(RoundedRectangle(cornerRadius: CuratrRadius.large))
    }

    /// Nothing at all when there's no icon — the name and description take the card alone.
    @ViewBuilder
    private var iconArea: some View {
        switch details.icon {
        case let .symbol(name, _, _):
            Image(systemName: name)
                .font(.system(size: 30))
                .foregroundStyle(foreground)
                .frame(height: 40)
        case .photo:
            ListIconView(icon: details.icon)
                .frame(width: 44, height: 44)
                .overlay(Circle().stroke(CuratrColor.border, lineWidth: 1))
                .clipShape(Circle())
        case .none:
            EmptyView()
        }
    }

    private var foreground: Color {
        if case let .symbol(_, iconColor, _) = details.icon { iconColor.color } else { CuratrColor.black }
    }

    private var background: Color {
        if case let .symbol(_, _, backgroundColor) = details.icon { backgroundColor.color } else { CuratrColor.white }
    }
}
