import SwiftUI

/// The Account's own Profile, from home's profile button: not the page others see, but where it's
/// edited — picture, display name, bio — alongside the Handle, which never changes, a link to share,
/// and "View My Profile" for the page as others see it (CONTEXT.md, Profile).
///
/// After a Report, an operator may hold the Profile, or Quarantine the Account: either way a banner
/// says so, and the Profile can't be saved until it's lifted.
///
/// A new picture is staged in `PhotoUploads` when picked and uploaded once the Profile naming it
/// has saved, as a List's photo icon is: the backend refuses bytes no row claims yet.
///
/// "Delete Account" sits at the bottom, reachable whatever else the screen shows — a Profile that
/// won't load, a Quarantine — since App Store review requires it always be available (#95).
struct OwnProfileView: View {
    /// After a save, so home's profile button shows the new picture.
    var onSaved: (Profile) -> Void = { _ in }

    @Environment(\.profileRepository) private var repository
    @Environment(PhotoUploads.self) private var photoUploads
    @Environment(\.moderationRepository) private var moderationRepository
    @State private var moderationNotice: ModerationNotice?
    @State private var profile: Profile?
    @State private var edit: ProfileEdit?
    @State private var loadErrorMessage: String?
    @State private var saveErrorMessage: String?
    @State private var isSaving = false
    @State private var isPickingPicture = false
    @Environment(\.requestAccountDeletion) private var requestAccountDeletion
    @State private var isConfirmingAccountDeletion = false
    @State private var isRequestingAccountDeletion = false
    @State private var accountDeletionErrorMessage: String?

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(CuratrColor.background)
            .navigationTitle("Your Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(isSaving ? "Saving…" : "Save", action: save)
                        .font(.muli(16, bold: true))
                        .disabled(!canSave)
                }
            }
            .task { await load() }
            .photoSourcePicker(isPresented: $isPickingPicture) { picked in
                guard let picture = picked.first else { return }
                discardUnsavedPicture()
                edit?.picture = picture
            }
            .alert(
                "Couldn't save your Profile",
                isPresented: Binding(get: { saveErrorMessage != nil }, set: { if !$0 { saveErrorMessage = nil } })
            ) {
                Button("OK", role: .cancel) { saveErrorMessage = nil }
            } message: {
                Text(saveErrorMessage ?? "")
            }
            .confirmationDialog("Delete your Account?", isPresented: $isConfirmingAccountDeletion, titleVisibility: .visible) {
                Button("Delete Account", role: .destructive, action: deleteAccount)
            } message: {
                Text(AccountDeletion.confirmationMessage)
            }
            .alert(
                "Couldn't delete your Account",
                isPresented: Binding(
                    get: { accountDeletionErrorMessage != nil },
                    set: { if !$0 { accountDeletionErrorMessage = nil } }
                )
            ) {
                Button("OK", role: .cancel) { accountDeletionErrorMessage = nil }
            } message: {
                Text(accountDeletionErrorMessage ?? "")
            }
    }

    private var canSave: Bool {
        guard let profile, let edit else { return false }
        return !isSaving && moderationNotice == nil && edit.issues.isEmpty && edit.hasChanges(from: profile)
    }

    @ViewBuilder
    private var content: some View {
        if let profile, let edit = Binding($edit) {
            ScrollView {
                VStack(alignment: .leading, spacing: CuratrSpacing.section) {
                    if let moderationNotice {
                        ModerationBanner(notice: moderationNotice)
                    }
                    pictureSection(edit)
                    displayNameField(edit, handle: profile.handle)
                    bioField(edit)
                    handleSection(profile.handle)
                    accountDeletionSection
                }
                .padding(.horizontal, CuratrSpacing.screenHorizontal)
                .padding(.vertical, CuratrSpacing.large)
            }
        } else if let loadErrorMessage {
            VStack(spacing: CuratrSpacing.medium) {
                Text("Couldn't load your Profile")
                    .font(.muli(18, bold: true))
                    .foregroundStyle(CuratrColor.black)
                Text(loadErrorMessage)
                    .font(.muli(14))
                    .foregroundStyle(CuratrColor.gray)
                    .multilineTextAlignment(.center)
                CuratrPillButton(title: "Try Again") { Task { await load() } }
                accountDeletionSection
                    .padding(.top, CuratrSpacing.section)
            }
            .padding(.horizontal, CuratrSpacing.section)
        } else {
            ProgressView()
        }
    }

    private func pictureSection(_ edit: Binding<ProfileEdit>) -> some View {
        VStack(spacing: CuratrSpacing.medium) {
            ProfilePictureView(picture: edit.wrappedValue.picture, size: 96)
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

    private func displayNameField(_ edit: Binding<ProfileEdit>, handle: String) -> some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            fieldLabel("Display Name")
            // With no name, the Profile goes by its Handle, so that's what the empty field shows.
            CuratrTextField(placeholder: "@\(handle)", text: edit.displayName)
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
                    .font(.muli(13, bold: true))
                    .foregroundStyle(remaining < 0 ? CuratrColor.error : CuratrColor.gray)
                    .accessibilityLabel("\(remaining) characters left")
            }
            CuratrCard {
                TextField("A line or two about you", text: edit.bio, axis: .vertical)
                    .font(.muli(14))
                    .foregroundStyle(CuratrColor.black)
                    .tint(CuratrColor.black)
                    .lineLimit(3...6)
            }
        }
    }

    private func handleSection(_ handle: String) -> some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            fieldLabel("Handle")
            Text("@\(handle)")
                .font(.muli(16, bold: true))
                .foregroundStyle(CuratrColor.black)
            Text("Your Profile's address. It can't be changed.")
                .font(.muli(13))
                .foregroundStyle(CuratrColor.gray)
            HStack(spacing: CuratrSpacing.small) {
                ShareLink(item: ProfileLink(handle: handle).url) {
                    Label("Share Profile", systemImage: "square.and.arrow.up")
                        .font(.muli(16, bold: true))
                        .foregroundStyle(CuratrColor.black)
                        .padding(.horizontal, CuratrSpacing.large)
                        .frame(height: 44)
                        .background(CuratrColor.white)
                        .overlay(Capsule().stroke(CuratrColor.border, lineWidth: 1))
                        .clipShape(Capsule())
                }
                .buttonStyle(.curatr)
                NavigationLink(value: ProfileRoute(handle: handle)) {
                    Text("View My Profile")
                        .font(.muli(16, bold: true))
                        .foregroundStyle(CuratrColor.white)
                        .padding(.horizontal, CuratrSpacing.large)
                        .frame(height: 44)
                        .background(CuratrColor.black)
                        .clipShape(Capsule())
                }
                .buttonStyle(.curatr)
            }
            .padding(.top, CuratrSpacing.small)
        }
    }

    private var accountDeletionSection: some View {
        Button(isRequestingAccountDeletion ? "Deleting…" : "Delete Account") {
            isConfirmingAccountDeletion = true
        }
        .font(.muli(16, bold: true))
        .foregroundStyle(CuratrColor.error)
        .disabled(isRequestingAccountDeletion)
        .frame(maxWidth: .infinity)
        .padding(.top, CuratrSpacing.section)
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
            .font(.muli(13, bold: true))
            .foregroundStyle(CuratrColor.gray)
    }

    private func issueText(_ text: String) -> some View {
        Text(text)
            .font(.muli(13))
            .foregroundStyle(CuratrColor.error)
    }

    private func load() async {
        do {
            let loaded = try await repository.loadOwnProfile()
            profile = loaded
            edit = ProfileEdit(profile: loaded)
            loadErrorMessage = nil
        } catch {
            if let message = error.loadFailureMessage { loadErrorMessage = message }
        }
        // Best effort, as on a List: with no answer, a save is refused with the reason anyway.
        if let notices = try? await moderationRepository.loadNotices() {
            moderationNotice = notices.ownProfileNotice
        }
    }

    private func save() {
        guard let edit, let previous = profile else { return }
        isSaving = true
        Task {
            defer { isSaving = false }
            do {
                let saved = try await repository.saveOwnProfile(edit)
                profile = saved
                self.edit = ProfileEdit(profile: saved)
                onSaved(saved)
                if let picture = saved.picture, picture != previous.picture {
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
