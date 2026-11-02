import SwiftUI

/// Picks or changes the Account's Handle (CONTEXT.md, Handle; #193): from its own Profile, or as
/// the prompt the first time one of its Lists goes Public — the moment its Profile becomes
/// visible, so the prompt says so. Skippable: the random Handle it started with keeps working.
///
/// The prompt pre-fills only a Handle the Account's own display name yields, never one from the
/// name sign-in gave, and counts as shown the moment it appears.
struct HandleSheet: View {
    enum Purpose {
        case change
        case firstPublic
    }

    let purpose: Purpose
    let own: OwnProfile
    /// The Profile as saved, or nil when nothing changed.
    var onDone: (OwnProfile?) -> Void = { _ in }

    @Environment(\.profileRepository) private var repository
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var isSaving = false
    @State private var errorMessage: String?

    private var issue: HandleIssue? {
        HandleChoice.issue(with: text)
    }

    private var isUnchanged: Bool {
        HandleChoice.normalized(text) == own.profile.handle
    }

    private var canSave: Bool {
        !isSaving && issue == nil && !isUnchanged
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: CuratrSpacing.large) {
                Text(title)
                    .curatrText(.modalTitle)
                Text(explanation)
                    .curatrText(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: CuratrSpacing.small) {
                    HStack(spacing: CuratrSpacing.xs) {
                        Text("@")
                            .curatrText(.body, color: CuratrColor.secondaryText)
                        TextField(own.profile.handle, text: $text)
                            .curatrText(.body)
                            .tint(CuratrColor.text)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .submitLabel(.done)
                            .onSubmit(save)
                            .accessibilityLabel("Handle")
                    }
                    .curatrFieldPill()
                    if !text.isEmpty, let issue {
                        Text(issue.message)
                            .curatrText(.caption, color: CuratrColor.error)
                    } else if let errorMessage {
                        Text(errorMessage)
                            .curatrText(.caption, color: CuratrColor.error)
                    }
                    Text(rule)
                        .curatrText(.caption)
                        .fixedSize(horizontal: false, vertical: true)
                }
                VStack(spacing: CuratrSpacing.medium) {
                    CuratrPillButton(title: isSaving ? "Saving…" : "Save Handle", fillWidth: true, action: save)
                        .disabled(!canSave)
                        .opacity(canSave ? 1 : 0.4)
                    CuratrPillButton(title: skipTitle, filled: false, fillWidth: true) {
                        onDone(nil)
                        dismiss()
                    }
                    .disabled(isSaving)
                }
                .padding(.top, CuratrSpacing.small)
            }
            .padding(.horizontal, CuratrSpacing.screenHorizontal)
            .padding(.vertical, CuratrSpacing.section)
        }
        .background(CuratrColor.background)
        .presentationDetents([.large])
        .interactiveDismissDisabled(isSaving)
        .task { await prepare() }
    }

    private var title: String {
        switch purpose {
        case .change: "Your Handle"
        case .firstPublic: "Your Profile is now public"
        }
    }

    private var explanation: String {
        switch purpose {
        case .change where own.isPublic:
            "Your Profile's address. Change it and the old one stops working straight away — nobody following it is sent to the new one."
        case .change:
            "Your Profile's address. Nobody can visit your Profile until you make a List Public."
        case .firstPublic:
            "Anyone can now visit your Profile at @\(own.profile.handle). It shows your display name, picture and bio, and your Public Lists. Pick the Handle it goes by, or keep this one."
        }
    }

    private var rule: String {
        if own.isPublic || purpose == .firstPublic {
            "While your Profile is public, you can change your Handle once every 30 days. 3–20 letters, digits or _."
        } else {
            "Change it as often as you like until your Profile is public. 3–20 letters, digits or _."
        }
    }

    private var skipTitle: String {
        switch purpose {
        case .change: "Cancel"
        case .firstPublic: "Keep @\(own.profile.handle)"
        }
    }

    private func prepare() async {
        switch purpose {
        case .change:
            text = own.profile.handle
        case .firstPublic:
            // Shown is enough: skipping it, or leaving the app, doesn't bring it back.
            try? await repository.markHandlePrompted()
            text = (try? await repository.suggestedHandle()) ?? ""
        }
    }

    private func save() {
        guard canSave else { return }
        isSaving = true
        errorMessage = nil
        Task {
            defer { isSaving = false }
            do {
                let saved = try await repository.setHandle(text)
                onDone(saved)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }
}

extension HandleSheet {
    /// Whether the first-Public prompt is due: it's shown once, the first time a save leaves one of
    /// the Account's Lists Public. With no answer, it isn't — a missed prompt costs nothing, since the
    /// Handle can be picked from the Profile any time.
    static func isPromptDue(after visibility: Visibility, in repository: ProfileRepository) async -> OwnProfile? {
        guard visibility == .public, let own = try? await repository.loadOwnProfile(), !own.handlePrompted else { return nil }
        return own
    }
}
