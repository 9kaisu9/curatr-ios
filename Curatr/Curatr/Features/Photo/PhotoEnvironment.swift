import SwiftUI

extension EnvironmentValues {
    /// Where Photos' bytes are fetched from, chosen once in `SignedInRootView` alongside the other
    /// backend-facing dependencies — real under `REAL_BACKEND`, fake otherwise. The default is only
    /// ever seen by a preview.
    @Entry var photoStore: PhotoStore = FakePhotoStore()

    /// Photos' pictures already fetched, made alongside `photoStore` in `SignedInRootView` so it
    /// lasts exactly as long as the signed-in session. The default is only ever seen by a preview.
    @Entry var photoImageCache = PhotoImageCache()
}
