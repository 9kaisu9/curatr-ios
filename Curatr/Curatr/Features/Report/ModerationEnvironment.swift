import SwiftUI

extension EnvironmentValues {
    /// Where Reports are sent and moderation notices read, chosen once alongside the other
    /// backend-facing dependencies — real under `REAL_BACKEND`, fake otherwise. An environment value
    /// rather than a parameter because a Report starts from wherever a List or Entry is shown. The
    /// default is only ever seen by a preview.
    @Entry var moderationRepository: ModerationRepository = FakeModerationRepository()
}
