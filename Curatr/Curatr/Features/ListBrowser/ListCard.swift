import SwiftUI

/// The two-column grid of List cards that home and the List browser both show.
struct ListGrid: View {
    let lists: [ListSummary]
    let onEdit: (ListSummary) -> Void
    let onShare: (ListSummary) -> Void

    var body: some View {
        ListGridLayout {
            ForEach(lists) { list in
                ListCard(list: list, onEdit: { onEdit(list) }, onShare: { onShare(list) })
            }
        }
    }
}

/// The Lists the Account Watches, in the same grid as its own: each a card while it can still be
/// read, or a dead tile once it can't.
struct WatchedListGrid: View {
    let watchedLists: [WatchedList]
    let onDismiss: (ListID) -> Void

    var body: some View {
        ListGridLayout {
            ForEach(watchedLists) { watched in
                switch watched {
                case let .available(list):
                    ListCard(list: list, onEdit: {}, onShare: {})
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

    var body: some View {
        if !watchedLists.isEmpty {
            VStack(alignment: .leading, spacing: CuratrSpacing.medium) {
                Text("Watching")
                    .font(.muli(22, bold: true))
                    .foregroundStyle(CuratrColor.black)
                WatchedListGrid(watchedLists: watchedLists, onDismiss: onDismiss)
            }
        }
    }
}

private struct ListGridLayout<Content: View>: View {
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
                .font(.muli(17, bold: true))
                .foregroundStyle(CuratrColor.gray)
                .lineLimit(2)
            Text("No longer available")
                .font(.muli(13))
                .foregroundStyle(CuratrColor.gray)
            Button("Dismiss", action: onDismiss)
                .font(.muli(13, bold: true))
                .foregroundStyle(CuratrColor.black)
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

/// One List in a two-column grid (home and the List browser alike), coloured by its own icon: a symbol icon's background
/// becomes the card's, and its symbol colour the text's, so each List reads at a glance as itself.
/// A photo icon, or none, keeps the plain white card with black text. Tapping the card opens its
/// Entries; long-pressing one the Account owns offers Edit List and Share List. A Watched List says
/// so, and offers neither — both are the owner's alone.
struct ListCard: View {
    let list: ListSummary
    let onEdit: () -> Void
    let onShare: () -> Void

    var body: some View {
        NavigationLink(value: list) {
            VStack(alignment: .leading, spacing: CuratrSpacing.xs) {
                iconArea
                Spacer(minLength: CuratrSpacing.medium)
                Text(list.details.name)
                    .font(.muli(17, bold: true))
                    .foregroundStyle(foreground)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                if !list.details.description.isEmpty {
                    Text(list.details.description)
                        .font(.muli(13))
                        .foregroundStyle(foreground.opacity(0.75))
                        .lineLimit(1)
                }
                if !list.access.isOwner {
                    Label("Watching", systemImage: "eye")
                        .font(.muli(12, bold: true))
                        .foregroundStyle(foreground.opacity(0.75))
                }
            }
            .padding(CuratrSpacing.cardPadding)
            .frame(maxWidth: .infinity, minHeight: 140, alignment: .topLeading)
            .background(background)
            .overlay(RoundedRectangle(cornerRadius: CuratrRadius.large).stroke(CuratrColor.border, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: CuratrRadius.large))
            .contentShape(RoundedRectangle(cornerRadius: CuratrRadius.large))
        }
        .buttonStyle(.curatr)
        .contextMenu {
            if list.access.isOwner {
                Button("Edit List", systemImage: "pencil", action: onEdit)
                Button("Share List", systemImage: "person.badge.plus", action: onShare)
            }
        }
    }

    /// Nothing at all when there's no icon — the name and description take the card alone.
    @ViewBuilder
    private var iconArea: some View {
        switch list.details.icon {
        case let .symbol(name, _, _):
            Image(systemName: name)
                .font(.system(size: 30))
                .foregroundStyle(foreground)
                .frame(height: 40)
        case .photo:
            ListIconView(icon: list.details.icon)
                .frame(width: 44, height: 44)
                .overlay(Circle().stroke(CuratrColor.border, lineWidth: 1))
                .clipShape(Circle())
        case .none:
            EmptyView()
        }
    }

    private var foreground: Color {
        if case let .symbol(_, iconColor, _) = list.details.icon { iconColor.color } else { CuratrColor.black }
    }

    private var background: Color {
        if case let .symbol(_, _, backgroundColor) = list.details.icon { backgroundColor.color } else { CuratrColor.white }
    }
}
