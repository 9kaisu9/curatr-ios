import SwiftUI

/// Pushes a Profile by its Handle — from a List's owner, or "View My Profile".
struct ProfileRoute: Hashable {
    let handle: String
}

/// An Account's Profile as anyone sees it (CONTEXT.md, Profile): its picture, name, Handle and bio,
/// then its Public Lists as cards in the same grid home shows Lists in. A card opens its List as a
/// Share Link does — read-only, with Watch — since the List is someone else's.
///
/// Reached only from a List's owner or a link to the Profile: there's no people search or directory
/// of Accounts anywhere in the app. Fetch-on-open, like every other screen (#6).
///
/// The Profile itself — its name, Handle, picture or bio — can be reported from here (#94), with no
/// List or Entry attached. Signed in only, as a List's Report is — a visitor reports from the
/// Profile's web page instead — and never on the Account's own Profile.
struct ProfileView: View {
    let handle: String
    let sharingRepository: SharingRepository
    let isSignedIn: Bool
    /// After a Watch lands from one of its Lists, so whatever shows the Account's Lists can refetch.
    var onWatched: () -> Void = {}
    /// False inside `ProfileSheet`, whose `CuratrModalHeader` already heads the screen — and which
    /// has no stack for a back button to pop.
    var showsNavBar = true

    @Environment(\.profileRepository) private var repository
    @State private var loaded: PublicProfile?
    @State private var loadErrorMessage: String?
    @State private var openedList: ProfileList?
    @State private var isReporting = false
    /// The signed-in Account's own Handle, so its own Profile doesn't offer Report; nil signed out.
    @State private var viewerHandle: String?

    var body: some View {
        if showsNavBar {
            screen
                .curatrNavBar("@\(handle)") {
                    if loaded?.profile.offersReport(toViewerWithHandle: viewerHandle) == true {
                        CuratrMoreMenu(items: [
                            CuratrMenuItem("Report Profile", systemImage: "flag") { isReporting = true },
                        ])
                    }
                }
        } else {
            screen
        }
    }

    private var screen: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(CuratrColor.background)
            .task { await load() }
            .curatrSheet(isPresented: $isReporting) {
                if let profile = loaded?.profile {
                    ReportView(subject: .profile(handle: profile.handle), subjectName: profile.summary.name)
                }
            }
            .curatrSheet(item: $openedList) { list in
                SharedListPreviewView(
                    link: list.shareLink,
                    repository: sharingRepository,
                    isSignedIn: isSignedIn,
                    onWatched: onWatched
                )
            }
    }

    @ViewBuilder
    private var content: some View {
        if let loaded {
            ScrollView {
                VStack(spacing: CuratrSpacing.section) {
                    header(loaded.profile)
                    lists(loaded.lists)
                }
                .padding(.horizontal, CuratrSpacing.screenHorizontal)
                .padding(.vertical, CuratrSpacing.large)
            }
            .refreshable { await load() }
        } else if let loadErrorMessage {
            VStack(spacing: CuratrSpacing.medium) {
                Text("Couldn't load this Profile")
                    .curatrText(.sectionTitle)
                Text(loadErrorMessage)
                    .curatrText(.secondary)
                    .multilineTextAlignment(.center)
                CuratrPillButton(title: "Try Again") { Task { await load() } }
            }
            .padding(.horizontal, CuratrSpacing.section)
        } else {
            ProgressView()
        }
    }

    private func header(_ profile: Profile) -> some View {
        VStack(spacing: CuratrSpacing.small) {
            ProfilePictureView(picture: profile.picture, size: 96)
            Text(profile.summary.name)
                .curatrText(.screenTitle)
                .multilineTextAlignment(.center)
            if profile.displayName != nil {
                Text("@\(profile.handle)")
                    .curatrText(.secondary)
            }
            if let bio = profile.bio {
                Text(bio)
                    .curatrText(.body)
                    .multilineTextAlignment(.center)
                    .padding(.top, CuratrSpacing.xs)
            }
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func lists(_ lists: [ProfileList]) -> some View {
        if lists.isEmpty {
            Text("No Public Lists yet")
                .curatrText(.sectionTitle, color: CuratrColor.gray)
        } else {
            let descriptions = lists.map(\.details.description)
            ListGridLayout {
                ForEach(Array(lists.enumerated()), id: \.element.id) { index, list in
                    Button { openedList = list } label: {
                        ListCardFace(
                            details: list.details,
                            // Someone else's List, held through an edit grant: the card says whose,
                            // so the Profile never passes it off as its own.
                            caption: list.owner.map { .init(text: "with @\($0.handle)") },
                            holdsDescriptionLine: ListCardFace.holdsDescriptionLine(at: index, among: descriptions)
                        )
                    }
                    .buttonStyle(.curatr)
                }
            }
        }
    }

    private func load() async {
        do {
            loaded = try await repository.loadProfile(handle: handle)
            loadErrorMessage = nil
            if isSignedIn, viewerHandle == nil {
                viewerHandle = try? await repository.loadOwnProfile().profile.handle
            }
        } catch {
            if let message = error.loadFailureMessage { loadErrorMessage = message }
        }
    }
}

/// A Profile opened over whatever's showing — from a List preview's owner, or a link to it — with
/// the sheet's own header to close it by.
struct ProfileSheet: View {
    let handle: String
    let sharingRepository: SharingRepository
    let isSignedIn: Bool
    var onWatched: () -> Void = {}

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            CuratrModalHeader(title: "Profile", onClose: { dismiss() })
            ProfileView(
                handle: handle, sharingRepository: sharingRepository, isSignedIn: isSignedIn, onWatched: onWatched,
                showsNavBar: false
            )
        }
        .background(CuratrColor.background)
    }
}

/// A List's owner, as a link to their Profile: "by Kai Su ›".
struct OwnerLinkLabel: View {
    let owner: ProfileSummary

    var body: some View {
        HStack(spacing: CuratrSpacing.xs) {
            Text("by \(owner.name)")
                .curatrText(.control)
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(CuratrColor.gray)
        }
        .foregroundStyle(CuratrColor.black)
        .accessibilityLabel("Owner: \(owner.name). Open Profile")
    }
}
