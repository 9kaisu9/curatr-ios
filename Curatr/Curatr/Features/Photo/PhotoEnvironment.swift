import SwiftUI

extension EnvironmentValues {
    /// Where Photos' bytes are fetched from, chosen once in `SignedInRootView` alongside the other
    /// backend-facing dependencies — real under `REAL_BACKEND`, fake otherwise. The default is only
    /// ever seen by a preview.
    @Entry var photoStore: PhotoStore = FakePhotoStore()
}
