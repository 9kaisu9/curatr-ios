import SwiftUI

extension EnvironmentValues {
    /// Where Profiles are read and the Account's own is saved, chosen once alongside the other
    /// backend-facing dependencies — real under `REAL_BACKEND`, fake otherwise. An environment value
    /// rather than a parameter because a Profile opens from wherever someone else's List shows its
    /// owner, sheets included. The default is only ever seen by a preview.
    @Entry var profileRepository: ProfileRepository = FakeProfileRepository()
}

extension EnvironmentValues {
    /// Asks for Account Deletion and signs out (`AuthSessionStore.requestAccountDeletion`, #95). Set
    /// once, where the signed-in app is built; the default is only ever seen by a preview.
    @Entry var requestAccountDeletion: @MainActor @Sendable () async throws -> Void = {}
}

extension EnvironmentValues {
    /// Signs the Account out on this device (`AuthSessionStore.signOut`). Set once, where the
    /// signed-in app is built; the default is only ever seen by a preview.
    @Entry var signOut: @MainActor @Sendable () async -> Void = {}
}

extension EnvironmentValues {
    /// The signed-in Account's Voice Entry decision, for its own Profile to show and withdraw. Set
    /// once, where the signed-in app is built; the default is only ever seen by a preview.
    @Entry var voiceEntryConsent: VoiceEntryConsentAccess = .none
}
