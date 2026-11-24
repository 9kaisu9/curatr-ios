import SwiftUI

/// The Account's own Profile, from home's profile button: not the page others see, but where it's
/// edited — picture, display name, bio, Handle — and, while it's public, a link to share and "View
/// My Profile" for the page as others see it (CONTEXT.md, Profile). It's public only while the
/// Account owns a Public List, and says which it is (#193).
///
/// The display name starts empty; the name sign-in gave is offered as a one-tap fill, never used
/// unasked.
///
/// After a Report, an operator may hold the Profile, or Quarantine the Account: either way a banner
/// says so, and the Profile can't be saved until it's lifted.
///
/// A new picture is staged in `PhotoUploads` when picked and uploaded once the Profile naming it
/// has saved, as a List's photo icon is: the backend refuses bytes no row claims yet.
///
/// "Your Data" sits at the bottom, reachable whatever else the screen shows — a Profile that won't
/// load, a Quarantine — since App Store review requires deletion always be available (#95), and
/// the Children's code wants every right one tap away (#194): Voice Entry's consent, withdrawn as
/// easily as it was given; a copy of the Account's data; a complaint about how it's used; the
/// privacy policy; and deleting the Account. "Sign Out" sits under it.
///
/// A Theme row opens the theme picker (#251). A Curatr Pro row sits above them (#249): a way to subscribe without first meeting a limit, and,
/// for a subscriber, that it's on and how many Voice Entries are left this month.
struct OwnProfileView: View {
    /// After a save, so home's profile button shows the new picture.
    var onSaved: (Profile) -> Void = { _ in }

    @Environment(\.profileRepository) private var repository
    @Environment(PhotoUploads.self) private var photoUploads
    @Environment(\.moderationRepository) private var moderationRepository
    @State private var moderationNotice: ModerationNotice?
    @State private var own: OwnProfile?
    @State private var isChangingHandle = false
    @State private var edit: ProfileEdit?
    @State private var loadErrorMessage: String?
    @State private var saveErrorMessage: String?
    @State private var isSaving = false
    @State private var isPickingPicture = false
    @Environment(\.signOut) private var signOut
    @State private var isSigningOut = false
    @Environment(\.requestAccountDeletion) private var requestAccountDeletion
    @State private var isConfirmingAccountDeletion = false
    @State private var isRequestingAccountDeletion = false
    @State private var accountDeletionErrorMessage: String?
    @Environment(\.voiceEntryConsent) private var voiceEntryConsent
    @State private var voiceEntryStatus: VoiceEntryConsentStatus?
    @State private var isWithdrawingVoiceEntry = false
    @State private var voiceEntryErrorMessage: String?
    @Environment(\.curatrPro) private var curatrPro
    /// What the server says the Account's Voice Entries are — `.monthly` only with Curatr Pro. `nil`
    /// until it loads, or if it can't, when the row still offers to subscribe.
    @State private var voiceEntryAllowance: VoiceEntryAllowance?
    @State private var isPresentingPaywall = false
    @Environment(ThemeStore.self) private var themes

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(CuratrColor.background)
            .curatrNavBar("Your Profile") {
                CuratrPillButton(title: isSaving ? "Saving…" : "Save", compact: true, action: save)
                    .disabled(!canSave)
            }
            .task { await load() }
            .photoSourcePicker(isPresented: $isPickingPicture) { picked in
                guard let picture = picked.first else { return }
                discardUnsavedPicture()
                edit?.picture = picture
            }
            .curatrErrorDialog("Couldn't save your Profile", message: $saveErrorMessage)
            .sheet(isPresented: $isChangingHandle) {
                if let own {
                    HandleSheet(purpose: .change, own: own) { saved in
                        guard let saved else { return }
                        self.own = saved
                        onSaved(saved.profile)
                    }
                }
            }
            .curatrActionSheet(
                "Delete your Account?",
                isPresented: $isConfirmingAccountDeletion,
                message: AccountDeletion.confirmationMessage,
                actions: [CuratrDialogAction("Delete Account", role: .destructive, action: deleteAccount)]
            )
            .curatrErrorDialog("Couldn't delete your Account", message: $accountDeletionErrorMessage)
            .curatrErrorDialog("Couldn't turn off Voice Entry", message: $voiceEntryErrorMessage)
            .curatrSheet(isPresented: $isPresentingPaywall) {
                PaywallView(reason: .subscribe) {
                    isPresentingPaywall = false
                    Task { await loadCuratrPro() }
                }
            }
    }

    private var profile: Profile? { own?.profile }

    private var canSave: Bool {
        guard let profile, let edit else { return false }
        return !isSaving && moderationNotice == nil && edit.issues.isEmpty && edit.hasChanges(from: profile)
    }

    @ViewBuilder
    private var content: some View {
        if let own, let edit = Binding($edit) {
            ScrollView {
                VStack(alignment: .leading, spacing: CuratrSpacing.section) {
                    if let moderationNotice {
                        ModerationBanner(notice: moderationNotice)
                    }
                    pictureSection(edit)
                    displayNameField(edit, own: own)
                    bioField(edit)
                    handleSection(own)
                    accountSection
                }
                .padding(.horizontal, CuratrSpacing.screenHorizontal)
                .padding(.vertical, CuratrSpacing.large)
            }
            .curatrScrollEdgeLine()
        } else if let loadErrorMessage {
            VStack(spacing: CuratrSpacing.medium) {
                Text("Couldn't load your Profile")
                    .curatrText(.sectionTitle)
                Text(loadErrorMessage)
                    .curatrText(.secondary)
                    .multilineTextAlignment(.center)
                CuratrPillButton(title: "Try Again") { Task { await load() } }
                accountSection
                    .padding(.top, CuratrSpacing.section)
            }
            .padding(.horizontal, CuratrSpacing.section)
        } else {
            ProgressView()
        }
    }

    private func pictureSection(_ edit: Binding<ProfileEdit>) -> some View {
        VStack(spacing: CuratrSpacing.medium) {
            ProfilePictureView(picture: edit.wrappedValue.picture, size: 96, opensFullScreen: true)
            HStack(spacing: CuratrSpacing.small) {
                CuratrPillButton(title: edit.wrappedValue.picture == nil ? "Add Photo" : "Change Photo", filled: false) {
                    isPickingPicture = true
                }
                if edit.wrappedValue.picture != nil {
                    CuratrPillButton(title: "Remove", filled: false) {
                        discardUnsavedPicture()
                        edit.wrappedValue.picture = nil
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func displayNameField(_ edit: Binding<ProfileEdit>, own: OwnProfile) -> some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            fieldLabel("Display Name (Optional)")
            // With no name, the Profile goes by its Handle, so that's what the empty field shows.
            CuratrTextField(placeholder: "@\(own.profile.handle)", text: edit.displayName)
            if let signedInName = own.signedInName, edit.wrappedValue.savedDisplayName == nil {
                Button("Use “\(signedInName)”") {
                    edit.wrappedValue.displayName = signedInName
                }
                .curatrText(.control)
                .underline()
                .buttonStyle(.curatr)
            }
            if edit.wrappedValue.issues.contains(.displayNameTooLong) {
                issueText("At most \(ProfileEdit.displayNameLimit) characters.")
            }
        }
    }

    private func bioField(_ edit: Binding<ProfileEdit>) -> some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            HStack {
                fieldLabel("Bio (Optional)")
                Spacer()
                let remaining = edit.wrappedValue.bioCharactersRemaining
                Text("\(remaining)")
                    .curatrText(.caption, color: remaining < 0 ? CuratrColor.error : CuratrColor.secondaryText)
                    .accessibilityLabel("\(remaining) characters left")
            }
            TextField("A line or two about you", text: edit.bio, axis: .vertical)
                .curatrText(.body)
                .lineLimit(3...6)
                .curatrTextArea()
        }
    }

    private func handleSection(_ own: OwnProfile) -> some View {
        let handle = own.profile.handle
        return VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            fieldLabel("Handle")
            HStack {
                Text("@\(handle)")
                    .curatrText(.rowTitle)
                Spacer()
                CuratrPillButton(title: "Change", filled: false, compact: true) {
                    isChangingHandle = true
                }
                .disabled(moderationNotice != nil || own.renamableFrom != nil)
            }
            if let renamableFrom = own.renamableFrom {
                Text("You can change it again on \(renamableFrom.formatted(date: .long, time: .omitted)).")
                    .curatrText(.caption)
            }
            Text(
                own.isPublic
                    ? "Your Profile is public while you have a Public List. Anyone can see it at this address."
                    : "Your Profile is private. Nobody can visit it until you make a List Public."
            )
            .curatrText(.caption)
            .fixedSize(horizontal: false, vertical: true)
            if own.isPublic {
                HStack(spacing: CuratrSpacing.small) {
                    ShareLink(item: ProfileLink(handle: handle).url) {
                        Label("Share Profile", systemImage: "square.and.arrow.up")
                            .curatrText(.button)
                            .padding(.horizontal, CuratrSpacing.large)
                            .frame(minHeight: 44)
                            .curatrShape(.pill, fill: CuratrColor.atRest, elevation: .pressable)
                    }
                    .buttonStyle(.curatr)
                    NavigationLink(value: ProfileRoute(handle: handle)) {
                        Text("View My Profile")
                            .curatrText(.button, color: CuratrColor.onMainAction)
                            .padding(.horizontal, CuratrSpacing.large)
                            .frame(minHeight: 44)
                            .curatrShape(.pill, fill: CuratrColor.mainAction, elevation: .pressable)
                    }
                    .buttonStyle(.curatr)
                }
                .padding(.top, CuratrSpacing.small)
            }
        }
    }

    private var accountSection: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.section) {
            curatrProSection
            // Nothing to pick while Curatr has one theme.
            if ThemeChoice.all.count > 1 {
                themeRow
            }
            yourDataSection
            CuratrPillButton(title: isSigningOut ? "Signing Out…" : "Sign Out", filled: false) {
                isSigningOut = true
                // On return the app is signed out, taking this screen with it.
                Task { await signOut() }
            }
            .disabled(isSigningOut || isRequestingAccountDeletion)
            .frame(maxWidth: .infinity)
        }
        .padding(.top, CuratrSpacing.section)
    }

    /// The theme in use, and the way to the picker (#251).
    private var themeRow: some View {
        NavigationLink(value: HomeRoute.theme) {
            HStack(spacing: CuratrSpacing.small) {
                Text("Theme")
                    .curatrText(.rowTitle)
                Spacer(minLength: CuratrSpacing.small)
                Text(themes.drawn(for: curatrPro.accountID).name)
                    .curatrText(.secondary)
                Image(systemName: "chevron.right")
                    .foregroundStyle(CuratrColor.secondaryText)
                    .accessibilityHidden(true)
            }
            .padding(CuratrSpacing.cardPadding)
            .frame(minHeight: 50)
            .curatrShape(.card, fill: CuratrColor.atRest, elevation: .pressable)
            .curatrContentShape(.card)
        }
        .buttonStyle(.curatr)
        .accessibilityIdentifier("theme-row")
    }

    private var yourDataSection: some View {
        let handle = profile?.handle
        return VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            fieldLabel("Your Data")
            CuratrCard {
                VStack(alignment: .leading, spacing: CuratrSpacing.medium) {
                    voiceEntryRow
                    Divider()
                    dataLink("Request a Copy of Your Data", destination: YourData.copyRequest(handle: handle))
                    Divider()
                    dataLink("Make a Complaint About How We Use Your Data", destination: YourData.complaint(handle: handle))
                    Divider()
                    dataLink("Privacy Policy", destination: YourData.privacyPolicyURL)
                    Divider()
                    Button(isRequestingAccountDeletion ? "Deleting…" : "Delete Account") {
                        isConfirmingAccountDeletion = true
                    }
                    .curatrText(.control, color: CuratrColor.error)
                    .buttonStyle(.curatr)
                    .disabled(isSigningOut || isRequestingAccountDeletion)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Text("Requests and complaints go to \(ModerationNotice.contactEmail). We reply to every complaint within 30 days.")
                .curatrText(.caption)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var curatrProSection: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            fieldLabel(CuratrPro.name)
            CuratrCard {
                HStack(alignment: .center, spacing: CuratrSpacing.small) {
                    Text(curatrProStatus)
                        .curatrText(.caption)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("curatr-pro-status")
                    Spacer(minLength: 0)
                    if voiceEntryAllowance?.hasCuratrPro != true {
                        CuratrPillButton(title: "Subscribe", compact: true) { isPresentingPaywall = true }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var curatrProStatus: String {
        guard let voiceEntryAllowance, voiceEntryAllowance.hasCuratrPro else {
            return CuratrPro.includes(monthlyVoiceEntries: voiceEntryAllowance?.monthlyAllowance)
                .joined(separator: ". ") + "."
        }
        return "On. \(voiceEntryAllowance.remaining) of \(voiceEntryAllowance.allowance) Voice Entries left this month."
    }

    /// One tap turns it off, as one tap turned it on (GDPR Art. 7(3)). Turning it back on is the mic's
    /// own question, the next time it's tapped.
    @ViewBuilder
    private var voiceEntryRow: some View {
        HStack(alignment: .center, spacing: CuratrSpacing.small) {
            VStack(alignment: .leading, spacing: CuratrSpacing.xs) {
                Text("Voice Entry")
                    .curatrText(.control)
                Text(
                    voiceEntryStatus == .accepted
                        ? "On. Your recordings go to AssemblyAI, and their transcripts to Anthropic."
                        : "Off. The mic asks before your first recording is sent anywhere."
                )
                .curatrText(.caption)
                .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if voiceEntryStatus == .accepted {
                CuratrPillButton(title: isWithdrawingVoiceEntry ? "Turning Off…" : "Turn Off", filled: false, compact: true, action: withdrawVoiceEntry)
                    .disabled(isWithdrawingVoiceEntry)
            }
        }
    }

    private func dataLink(_ title: String, destination: URL) -> some View {
        Link(destination: destination) {
            HStack {
                Text(title)
                    .curatrText(.control)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: CuratrSpacing.small)
                Image(systemName: "arrow.up.right")
                    .foregroundStyle(CuratrColor.secondaryText)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.curatr)
    }

    private func withdrawVoiceEntry() {
        isWithdrawingVoiceEntry = true
        Task {
            defer { isWithdrawingVoiceEntry = false }
            do {
                try await voiceEntryConsent.withdraw()
                voiceEntryStatus = .declined
            } catch {
                voiceEntryErrorMessage = "Voice Entry is still on. Check your connection and try again."
            }
        }
    }

    /// On success the app signs out, taking this screen with it.
    private func deleteAccount() {
        isRequestingAccountDeletion = true
        Task {
            defer { isRequestingAccountDeletion = false }
            do {
                try await requestAccountDeletion()
            } catch {
                accountDeletionErrorMessage = "Nothing was deleted. Check your connection and try again."
            }
        }
    }

    private func fieldLabel(_ text: String) -> some View {
        Text(text)
            .curatrText(.rowTitle)
    }

    private func issueText(_ text: String) -> some View {
        Text(text)
            .curatrText(.caption, color: CuratrColor.error)
    }

    private func load() async {
        do {
            let loaded = try await repository.loadOwnProfile()
            own = loaded
            edit = ProfileEdit(profile: loaded.profile)
            loadErrorMessage = nil
        } catch {
            if let message = error.loadFailureMessage { loadErrorMessage = message }
        }
        voiceEntryStatus = try? await voiceEntryConsent.status()
        await loadCuratrPro()
        // Best effort, as on a List: with no answer, a save is refused with the reason anyway.
        if let notices = try? await moderationRepository.loadNotices() {
            moderationNotice = notices.ownProfileNotice
        }
    }

    private func loadCuratrPro() async {
        voiceEntryAllowance = try? await curatrPro.voiceEntryAllowance()
        if let voiceEntryAllowance {
            themes.record(hasCuratrPro: voiceEntryAllowance.hasCuratrPro, for: curatrPro.accountID)
        }
    }

    private func save() {
        guard let edit, let previous = profile else { return }
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                let saved = try await repository.saveOwnProfile(edit)
                own = saved
                self.edit = ProfileEdit(profile: saved.profile)
                onSaved(saved.profile)
                if let picture = saved.profile.picture, picture != previous.picture {
                    await photoUploads.upload([picture])
                }
            } catch {
                saveErrorMessage = error.localizedDescription
            }
        }
    }

    /// Forgets a picture picked but never saved, once another pick replaces it or it's removed
    /// again. `discard` leaves a picture already sent alone.
    private func discardUnsavedPicture() {
        guard let picture = edit?.picture, picture != profile?.picture else { return }
        photoUploads.discard([picture])
    }
}
