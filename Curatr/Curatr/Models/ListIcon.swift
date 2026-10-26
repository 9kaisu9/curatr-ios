import Foundation

/// A List's image, per CONTEXT.md's List entry: either a curated symbol or a photo the owner took
/// or picked instead. Either way it's purely decorative — identifying the List at a glance — and
/// carries no other meaning. Its colours are the List's own (`ListDetails.cardColor` and
/// `fontColor`), not the icon's.
enum ListIcon: Hashable, Sendable {
    /// An SF Symbol name, picked from `IconPickerModalView.options`, drawn in the List's font colour
    /// on its card colour.
    case symbol(name: String)
    /// A photo taken with the camera or picked from the library, downscaled exactly as a Photo is
    /// (`PhotoDownscale`) and held the same way: its bytes in the `photo` Storage bucket under this
    /// id, uploaded through `PhotoUploads` once the List saves (#105).
    case photo(PhotoID)
}

extension ListIcon {
    /// The photo icon's id, `nil` for a symbol — what the List flows stage, upload and discard.
    var photoID: PhotoID? {
        if case let .photo(photoID) = self { photoID } else { nil }
    }
}
