import SwiftUI

/// Where a grant-link or Share Link opens: the List as it is, read-only, before anything is
/// claimed or Watched. Opening it needs no Account and leaves no record (ADR-0004). Watching, or
/// accepting an edit invite, does need one. Each Entry opens to its own screen, every Field shown,
/// as on the Share Link page — but nothing there to edit, delete or report.
///
/// Signed out, the action is "Sign In to Watch": `onSignInToWatch` hands the link back so it can
/// be Watched once sign-in lands. That path reopens this view with `watchOnOpen`, so the choice the
/// person already made isn't asked for twice.
struct SharedListPreviewView: View {
    let link: SharingLink
    let repository: SharingRepository
    let isSignedIn: Bool
    var watchOnOpen = false
    var onSignInToWatch: () -> Void = {}
    /// After a Watch lands, so whatever shows the Account's Lists can refetch.
    var onWatched: () -> Void = {}

    @Environment(\.dismiss) private var dismiss
    @Environment(\.curatrAppearance) private var appearance
    @Environment(\.photoStore) private var fallbackPhotoStore

    /// Where this preview's Photos come from: signed by the link, since whoever is looking can't see
    /// the List yet (#107). Made once, so its signed URLs last as long as the preview does.
    @State private var linkPhotoStore: PhotoStore?

    @State private var preview: SharedListPreview?
    @State private var loadErrorMessage: String?
    /// False once the link is known to open nothing, which trying again can't change.
    @State private var canRetryLoad = false
    @State private var isWatching = false
    @State private var didWatch = false
    @State private var watchErrorMessage: String?
    @State private var ownerProfile: ProfileSummary?
    @State private var openedEntry: Entry?

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                CuratrModalHeader(title: title, onClose: { dismiss() })
                content
            }
            .background(CuratrColor.background)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(item: $openedEntry) { entry in
                if let preview {
                    EntryDetailView(
                        entry: entry,
                        schema: preview.schema,
                        entryRepository: nil,
                        listID: preview.listID,
                        canEdit: false,
                        canReport: false
                    )
                    .curatrPage(preview.details.palette(in: appearance).page)
                }
            }
        }
        // On the stack, so an opened Entry's Photos are signed by the link too.
        .environment(\.photoStore, linkPhotoStore ?? fallbackPhotoStore)
        .task { await load() }
        // Over the preview rather than pushed, and outside the link's Photo store: a Profile's
        // pictures are signed as any Profile's are, not by this link.
        .curatrSheet(item: $ownerProfile) { owner in
            ProfileSheet(handle: owner.handle, sharingRepository: repository, isSignedIn: isSignedIn, onWatched: onWatched)
        }
        .curatrErrorDialog("Couldn't Watch this List", message: $watchErrorMessage)
    }

    private var title: String {
        link.isGrant ? "Invitation" : "Shared List"
    }

    @ViewBuilder
    private var content: some View {
        if let preview {
            ZStack(alignment: .bottom) {
                ScrollView {
                    VStack(spacing: CuratrSpacing.medium) {
                        header(preview)
                        if preview.entries.isEmpty {
                            Text("No Entries yet")
                                .curatrText(.sectionTitle, color: CuratrColor.secondaryText)
                                .padding(.top, CuratrSpacing.large)
                        }
                        ForEach(preview.entries) { entry in
                            Button { openedEntry = entry } label: {
                                EntryRow(entry: entry, showsRating: preview.schema.ratingEnabled)
                            }
                            .buttonStyle(.curatr)
                        }
                    }
                    .padding(.horizontal, CuratrSpacing.screenHorizontal)
                    .padding(.top, CuratrSpacing.large)
                    .padding(.bottom, CuratrSpacing.floatingControlsClearance)
                }
                .curatrScrollEdgeLine()
                action(preview)
                    .padding(.horizontal, CuratrSpacing.screenHorizontal)
                    .padding(.bottom, CuratrSpacing.large)
            }
        } else if let loadErrorMessage {
            VStack(spacing: CuratrSpacing.medium) {
                Text("Can't open this link")
                    .curatrText(.sectionTitle)
                Text(loadErrorMessage)
                    .curatrText(.secondary)
                    .multilineTextAlignment(.center)
                if canRetryLoad {
                    CuratrPillButton(title: "Try Again") { Task { await load() } }
                }
            }
            .padding(.horizontal, CuratrSpacing.section)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func header(_ preview: SharedListPreview) -> some View {
        VStack(spacing: CuratrSpacing.small) {
            ListIconView(
                icon: preview.details.icon,
                cardColor: preview.details.cardColor,
                secondColor: preview.details.secondColor,
                symbolSize: 32
            )
                .frame(width: 80, height: 80)
                // A circle whatever the look, as a profile picture is: it's who's sharing, not a control.
                .clipShape(Circle())
                .curatrBorder(literal: Circle())
            Text(preview.details.name)
                .curatrText(.screenTitle)
                .multilineTextAlignment(.center)
            if let owner = preview.owner {
                Button { ownerProfile = owner } label: {
                    OwnerLinkLabel(owner: owner)
                }
                .buttonStyle(.curatr)
            }
            if !preview.details.description.isEmpty {
                Text(preview.details.description)
                    .curatrText(.secondary)
                    .multilineTextAlignment(.center)
            }
            Text(invitationLine(preview))
                .curatrText(.caption)
                .multilineTextAlignment(.center)
            if !didWatch {
                Text(Self.identityNotice(joining: preview.permission == .edit && link.isGrant, owner: preview.owner))
                    .curatrText(.caption)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.bottom, CuratrSpacing.medium)
    }

    private func invitationLine(_ preview: SharedListPreview) -> String {
        switch (link, preview.permission) {
        case (.grant, .edit): "You're invited to view and add Entries to this List."
        case (.grant, .view): "You're invited to Watch this List."
        case (.shareLink, _): "Watch this List to keep it with your own."
        }
    }

    /// Said before Watching or joining: it isn't anonymous (Children's code standards 4 and 9;
    /// #194). Watching a Public List puts the watcher on its owner's list of who watches.
    static func identityNotice(joining: Bool, owner: ProfileSummary?) -> String {
        let who = owner?.name ?? "The owner"
        return joining ? "\(who) will see that you've joined." : "\(who) will see that you're watching."
    }

    @ViewBuilder
    private func action(_ preview: SharedListPreview) -> some View {
        let verb = preview.permission == .edit && link.isGrant ? "Join" : "Watch"
        if didWatch {
            VStack(spacing: CuratrSpacing.small) {
                Text("It's in your Lists now.")
                    .curatrText(.rowTitle)
                CuratrPillButton(title: "Done", fillWidth: true) { dismiss() }
            }
        } else if isSignedIn {
            CuratrPillButton(title: isWatching ? "\(verb)ing…" : "\(verb) List", fillWidth: true, action: watch)
                .disabled(isWatching)
        } else {
            CuratrPillButton(title: "Sign In to \(verb)", fillWidth: true) {
                onSignInToWatch()
                dismiss()
            }
        }
    }

    private func load() async {
        if linkPhotoStore == nil {
            linkPhotoStore = repository.photoStore(for: link)
        }
        do {
            preview = try await repository.open(link)
            loadErrorMessage = nil
            if watchOnOpen && isSignedIn {
                watch()
            }
        } catch {
            if let message = error.loadFailureMessage {
                loadErrorMessage = message
                canRetryLoad = (error as? SharingRepositoryError) != .linkNotFound
            }
        }
    }

    private func watch() {
        guard !isWatching else { return }
        isWatching = true
        Task {
            defer { isWatching = false }
            do {
                _ = try await repository.watch(link)
                didWatch = true
                onWatched()
            } catch {
                watchErrorMessage = error.localizedDescription
            }
        }
    }
}
