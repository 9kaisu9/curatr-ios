import SwiftUI

extension EnvironmentValues {
    /// Where Profiles are read and the Account's own is saved, chosen once alongside the other
    /// backend-facing dependencies — real under `REAL_BACKEND`, fake otherwise. An environment value
    /// rather than a parameter because a Profile opens from wherever someone else's List shows its
    /// owner, sheets included. The default is only ever seen by a preview.
    @Entry var profileRepository: ProfileRepository = FakeProfileRepository()
}
