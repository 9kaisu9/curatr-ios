import SwiftUI

@main
struct CuratrApp: App {
    @State private var authSessionStore = AppSession.shared.auth
    /// A grant-link or Share Link the app was just opened with, shown over whichever root is up.
    @State private var openedLink: OpenedLink?
    /// A link someone chose to Watch while signed out, Watched as soon as sign-in lands.
    @State private var linkToWatchAfterSignIn: SharingLink?
    /// A Profile link the app was just opened with, shown over whichever root is up.
    @State private var openedProfile: ProfileLink?
    /// Signed out, opening a link needs no Account at all (ADR-0004), so this one sends only the
    /// anon key.
    @State private var signedOutSharingRepository: SharingRepository = {
        #if REAL_BACKEND
        SupabaseSharingRepository(accountSession: nil)
        #else
        FakeSharingRepository()
        #endif
    }()
    /// Signed out, there's no Account to sign Photo URLs for, so a signed-out sheet's profile
    /// pictures show as their placeholders — a link's preview signs its own Photos by the link
    /// (`SharingRepository.photoStore(for:)`) — but `PhotoImage` still needs these to draw one.
    @State private var signedOutPhotoUploads = PhotoUploads(store: FakePhotoStore())
    /// Signed out, a Profile is as readable as on the web.
    @State private var signedOutProfileRepository: ProfileRepository = {
        #if REAL_BACKEND
        SupabaseProfileRepository(accountSession: nil)
        #else
        FakeProfileRepository()
        #endif
    }()

    init() {
        CuratrProgressViewStyle.tintRefreshControls()
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if let accountSession = authSessionStore.accountSession {
                    SignedInRootView(
                        services: AppSession.shared.services(for: accountSession),
                        openedLink: $openedLink,
                        openedProfile: $openedProfile,
                        linkToWatchAfterSignIn: $linkToWatchAfterSignIn
                    )
                    .environment(\.signOut) { await authSessionStore.signOut() }
                    .environment(\.requestAccountDeletion) { try await authSessionStore.requestAccountDeletion() }
                } else {
                    SignInView(store: authSessionStore)
                        .curatrSheet(item: $openedLink) { opened in
                            SharedListPreviewView(
                                link: opened.link,
                                repository: signedOutSharingRepository,
                                isSignedIn: false,
                                onSignInToWatch: { linkToWatchAfterSignIn = opened.link }
                            )
                        }
                        .curatrSheet(item: $openedProfile) { opened in
                            ProfileSheet(handle: opened.handle, sharingRepository: signedOutSharingRepository, isSignedIn: false)
                        }
                        .environment(signedOutPhotoUploads)
                        .environment(\.photoStore, FakePhotoStore())
                        .environment(\.profileRepository, signedOutProfileRepository)
                }
            }
            .onChange(of: authSessionStore.accountSession?.accountID) { _, accountID in
                if accountID == nil { AppSession.shared.forgetServices() }
                // The Lists Siri knows by name are the signed-in Account's.
                CuratrShortcuts.updateAppShortcutParameters()
            }
            .onOpenURL { url in
                if let opening = SharingLink.opening(url) {
                    // Signed out, a Watch link opens like any other and offers "Sign In to Watch".
                    openedLink = OpenedLink(link: opening.link, watchOnOpen: opening.watchOnOpen)
                } else if let link = ProfileLink(url: url) {
                    openedProfile = link
                }
            }
            // Light, Dark or Follow System, as chosen on the Account's own Profile, for what Curatr
            // and the system draw alike (date pickers, the keyboard, alerts).
            .modifier(AppearanceModifier())
            // So a screen can set the status bar's colour over its own picture (a List's photo).
            .onAppear { StatusBarHost.install() }
            .progressViewStyle(.curatr)
        }
    }
}

/// A link being shown, and whether to Watch it as soon as it opens — the case after a signed-out
/// "Sign In to Watch".
struct OpenedLink: Identifiable {
    let id = UUID()
    let link: SharingLink
    var watchOnOpen = false
}

/// The signed-in app: home, over the Account's services.
private struct SignedInRootView: View {
    private let services: AccountServices
    private let session = AppSession.shared
    @Binding private var openedLink: OpenedLink?
    @Binding private var openedProfile: ProfileLink?
    @Binding private var linkToWatchAfterSignIn: SharingLink?
    /// Bumped when a Watch lands from a link, so home refetches the Account's Lists.
    @State private var listsRefreshID = 0
    /// State rather than a constant: it's a cache, and this view's init runs again whenever its
    /// parent redraws, which would otherwise start it empty.
    @State private var photoImageCache = PhotoImageCache()
    /// Add Entry on a List, filled in with what Siri heard, for home to open (#234).
    @State private var routeFromSiri: ListRoute?
    @State private var isPresentingConsent = false
    @State private var consentErrorMessage: String?
    @State private var isPresentingPaywall = false
    @Environment(\.scenePhase) private var scenePhase

    private var accountSession: AccountSession { services.accountSession }

    init(
        services: AccountServices,
        openedLink: Binding<OpenedLink?>,
        openedProfile: Binding<ProfileLink?>,
        linkToWatchAfterSignIn: Binding<SharingLink?>
    ) {
        self.services = services
        _openedLink = openedLink
        _openedProfile = openedProfile
        _linkToWatchAfterSignIn = linkToWatchAfterSignIn
    }

    var body: some View {
        HomeView(
            repository: services.schemaRepository,
            entryRepository: services.entryRepository,
            sharingRepository: services.sharingRepository,
            refreshID: listsRefreshID,
            routeFromSiri: $routeFromSiri
        ) { list, opening in
            ListEntriesView(
                list: list,
                repository: services.schemaRepository,
                entryRepository: services.entryRepository,
                sharingRepository: services.sharingRepository,
                loadVoiceEntryAllowance: { try? await services.allowanceStore.allowance() },
                opening: opening
            ) { schema, writingStyle, start in
                AddEntryView(
                    listID: list.id,
                    schema: schema,
                    writingStyle: writingStyle,
                    entryRepository: services.entryRepository,
                    transcriber: services.transcriber,
                    fallbackTranscriber: services.fallbackTranscriber,
                    entryExtractor: services.entryExtractor,
                    accountSession: accountSession,
                    consentStore: services.consentStore,
                    allowanceStore: services.allowanceStore,
                    start: start
                )
            }
        }
        // The sheets sit inside the environment below, not outside it: a sheet's content gets the
        // environment where `.sheet` is attached, so attached after these it got none of them, and
        // the first Photo in a link's preview crashed reaching for `PhotoUploads`.
        .curatrSheet(item: $openedProfile) { opened in
            ProfileSheet(
                handle: opened.handle,
                sharingRepository: services.sharingRepository,
                isSignedIn: true,
                onWatched: { listsRefreshID += 1 }
            )
        }
        .curatrSheet(item: $openedLink) { opened in
            SharedListPreviewView(
                link: opened.link,
                repository: services.sharingRepository,
                isSignedIn: true,
                watchOnOpen: opened.watchOnOpen,
                onWatched: { listsRefreshID += 1 }
            )
        }
        .curatrSheet(isPresented: $isPresentingConsent) {
            VoiceEntryConsentView(onDecision: recordConsent)
                .curatrErrorDialog("Couldn't save your choice", message: $consentErrorMessage)
        }
        .curatrSheet(isPresented: $isPresentingPaywall) {
            PaywallView(reason: .voiceEntriesUsed) { isPresentingPaywall = false }
        }
        // Once nothing is presented: a sheet can't open over another, and the one that's up may hold
        // something unsaved.
        .task(id: session.siriOpening) {
            guard let opening = session.siriOpening else { return }
            while UIApplication.shared.isPresentingModally {
                try? await Task.sleep(for: .milliseconds(300))
                if Task.isCancelled { return }
            }
            session.siriOpening = nil
            open(opening)
        }
        .environment(services.photoUploads)
        .environment(\.photoStore, services.photoStore)
        .environment(\.photoImageCache, photoImageCache)
        .environment(\.profileRepository, services.profileRepository)
        .environment(\.moderationRepository, services.moderationRepository)
        .environment(\.voiceEntryConsent, VoiceEntryConsentAccess(store: services.consentStore, accountID: accountSession.accountID))
        .environment(\.listProposals, ListProposalAccess(
            proposer: services.listProposer,
            transcriber: services.listDescriptionTranscriber,
            // The on-device fallback itself, never `fallbackTranscriber`, whose outbox would keep it.
            fallbackTranscriber: AppleOnDeviceTranscriber(),
            consentStore: services.consentStore,
            accountID: accountSession.accountID
        ))
        .environment(\.curatrPro, CuratrProAccess(
            accountID: accountSession.accountID,
            subscriptionStore: services.subscriptionStore,
            voiceEntryAllowanceStore: services.allowanceStore,
            listAllowanceStore: services.listAllowanceStore
        ))
        .task {
            if let link = linkToWatchAfterSignIn {
                linkToWatchAfterSignIn = nil
                openedLink = OpenedLink(link: link, watchOnOpen: true)
            }
        }
        // Renewals, refunds and approved Ask to Buy purchases reach the server while the app is
        // open, not only when someone next opens the paywall.
        .task { await services.subscriptionStore.recordTransactionUpdates(for: accountSession.accountID) }
        // Photos an earlier launch staged and never saw uploaded — the app quit first (#104).
        .task { await services.photoUploads.resume() }
        // Drains on sign-in (the stream's first value, if online) and whenever the network comes
        // back. Coming back to the foreground drains too: the fallback runs when the cloud call
        // timed out or couldn't reach the host, which can happen with the path still "available",
        // so no path change would follow it.
        .task {
            for await _ in NetworkAvailability.becameAvailable() {
                await services.drainQueuedTranscripts()
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await services.drainQueuedTranscripts() }
            }
        }
    }

    /// The screen Siri sent the user here for (#234).
    private func open(_ opening: SiriOpening) {
        switch opening {
        // Signed in already, by the time this view is showing.
        case .signIn: break
        case .voiceEntryConsent: isPresentingConsent = true
        case .curatrPro: isPresentingPaywall = true
        case let .speakEntry(list): routeFromSiri = ListRoute(list: list, opening: .speakingEntry)
        case let .addEntry(list, entry): routeFromSiri = ListRoute(list: list, opening: .finishingEntry(entry))
        }
    }

    private func recordConsent(_ accepted: Bool) {
        Task {
            do {
                try await services.consentStore.recordDecision(accepted ? .accepted : .declined, for: accountSession.accountID)
                isPresentingConsent = false
            } catch {
                consentErrorMessage = error.localizedDescription
            }
        }
    }
}

private extension UIApplication {
    /// Whether any sheet, cover or dialog is up, or still on its way out.
    var isPresentingModally: Bool {
        connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
            .contains { $0.rootViewController?.presentedViewController != nil }
    }
}
