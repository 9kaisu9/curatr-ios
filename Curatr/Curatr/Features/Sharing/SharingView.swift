import SwiftUI

/// The owner's Sharing sheet for one List: invite someone through a grant-link, hand out the Share
/// Link of a Public List, and see — and revoke — who else reaches it (#88).
///
/// Visibility itself isn't here. It's List identity, edited with the rest of it in Edit List
/// (ADR-0008). This sheet is the named-grant half of Sharing, plus the Share Link it already
/// implies.
///
/// Fetch-on-open, like everything else (#6): membership loads when the sheet appears and again
/// after a revoke.
struct SharingView: View {
    let list: ListSummary
    let repository: SharingRepository

    @Environment(\.dismiss) private var dismiss

    @State private var membership: Membership?
    @State private var shareLink: SharingLink?
    @State private var loadErrorMessage: String?
    @State private var invite: Invite?
    @State private var isCreatingInvite = false
    @State private var revoking: Membership.Grant?
    @State private var errorMessage: String?

    /// A grant-link just generated, waiting to be sent. Each is single-use, for one invitee.
    private struct Invite: Equatable {
        let link: SharingLink
        let permission: Permission
    }

    var body: some View {
        VStack(spacing: 0) {
            CuratrModalHeader(title: "Share List", onClose: { dismiss() })
            content
        }
        .background(CuratrColor.background)
        .task { await load() }
        .confirmationDialog(
            "Remove \(revoking?.name ?? "")?",
            isPresented: Binding(get: { revoking != nil }, set: { if !$0 { revoking = nil } }),
            titleVisibility: .visible,
            presenting: revoking
        ) { grant in
            Button("Remove", role: .destructive) { revoke(grant) }
        } message: { _ in
            Text("They lose access to this List straight away.")
        }
        .alert(
            "Something went wrong",
            isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })
        ) {
            Button("OK", role: .cancel) { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    @ViewBuilder
    private var content: some View {
        if let membership {
            ScrollView {
                VStack(alignment: .leading, spacing: CuratrSpacing.large) {
                    inviteCard
                    if let shareLink {
                        shareLinkCard(shareLink)
                    }
                    peopleCard(membership)
                }
                .padding(.horizontal, CuratrSpacing.screenHorizontal)
                .padding(.vertical, CuratrSpacing.large)
            }
            .refreshable { await load() }
        } else if let loadErrorMessage {
            ListsLoadErrorView(title: "Couldn't load Sharing", message: loadErrorMessage) {
                Task { await load() }
            }
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var inviteCard: some View {
        CuratrCard {
            VStack(alignment: .leading, spacing: CuratrSpacing.small) {
                Text("Invite Someone")
                    .font(.muli(16, bold: true))
                    .foregroundStyle(CuratrColor.black)
                Text("Each invite link works once, for one person, and expires after 7 days. They sign in to accept it.")
                    .font(.muli(13))
                    .foregroundStyle(CuratrColor.gray)
                if let invite {
                    ShareLink(item: invite.link.url) {
                        Label(
                            invite.permission == .edit ? "Send Edit Invite" : "Send View Invite",
                            systemImage: "square.and.arrow.up"
                        )
                        .font(.muli(14, bold: true))
                        .foregroundStyle(CuratrColor.black)
                    }
                    .buttonStyle(.curatr)
                    Button("New Invite") { self.invite = nil }
                        .font(.muli(13))
                        .foregroundStyle(CuratrColor.gray)
                        .buttonStyle(.curatr)
                } else {
                    HStack(spacing: CuratrSpacing.small) {
                        CuratrPillButton(title: "Can View", filled: false, fillWidth: true) {
                            createInvite(.view)
                        }
                        CuratrPillButton(title: "Can Edit", filled: false, fillWidth: true) {
                            createInvite(.edit)
                        }
                    }
                    .disabled(isCreatingInvite)
                    .padding(.top, CuratrSpacing.xs)
                }
            }
        }
    }

    private func shareLinkCard(_ link: SharingLink) -> some View {
        CuratrCard {
            VStack(alignment: .leading, spacing: CuratrSpacing.small) {
                Text("Share Link")
                    .font(.muli(16, bold: true))
                    .foregroundStyle(CuratrColor.black)
                Text("This List is Public. Anyone with its Share Link can view and Watch it.")
                    .font(.muli(13))
                    .foregroundStyle(CuratrColor.gray)
                ShareLink(item: link.url) {
                    Label("Share Link", systemImage: "square.and.arrow.up")
                        .font(.muli(14, bold: true))
                        .foregroundStyle(CuratrColor.black)
                }
                .buttonStyle(.curatr)
            }
        }
    }

    private func peopleCard(_ membership: Membership) -> some View {
        CuratrCard {
            VStack(alignment: .leading, spacing: CuratrSpacing.medium) {
                Text("People")
                    .font(.muli(16, bold: true))
                    .foregroundStyle(CuratrColor.black)
                if membership.grants.isEmpty && membership.watchers.isEmpty {
                    Text("Nobody else has access yet.")
                        .font(.muli(13))
                        .foregroundStyle(CuratrColor.gray)
                }
                ForEach(membership.grants) { grant in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(grant.name)
                                .font(.muli(14, bold: true))
                                .foregroundStyle(CuratrColor.black)
                            Text(grant.permission == .edit ? "Can edit" : "Can view")
                                .font(.muli(12))
                                .foregroundStyle(CuratrColor.gray)
                        }
                        Spacer()
                        Button("Remove") { revoking = grant }
                            .font(.muli(13, bold: true))
                            .foregroundStyle(CuratrColor.error)
                            .buttonStyle(.curatr)
                    }
                }
                if !membership.watchers.isEmpty {
                    Text("Watching through the Share Link")
                        .font(.muli(13, bold: true))
                        .foregroundStyle(CuratrColor.gray)
                        .padding(.top, CuratrSpacing.xs)
                    ForEach(membership.watchers) { watcher in
                        Text(watcher.name)
                            .font(.muli(14, bold: true))
                            .foregroundStyle(CuratrColor.black)
                    }
                    // No per-Watcher removal: an open link can't be revoked for one person (ADR-0004).
                    Text("To cut off everyone watching through the Share Link, regenerate it in Edit List.")
                        .font(.muli(12))
                        .foregroundStyle(CuratrColor.gray)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func load() async {
        do {
            async let loadedMembership = repository.loadMembership(for: list.id)
            async let loadedShareLink = repository.loadShareLink(for: list.id)
            (membership, shareLink) = try await (loadedMembership, loadedShareLink)
            loadErrorMessage = nil
        } catch {
            if let message = error.loadFailureMessage { loadErrorMessage = message }
        }
    }

    private func createInvite(_ permission: Permission) {
        isCreatingInvite = true
        Task {
            defer { isCreatingInvite = false }
            do {
                invite = Invite(link: try await repository.createGrantLink(for: list.id, permission: permission), permission: permission)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private func revoke(_ grant: Membership.Grant) {
        Task {
            do {
                try await repository.revokeGrant(on: list.id, from: grant.accountID)
                await load()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}
