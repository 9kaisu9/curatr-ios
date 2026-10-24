import Foundation

/// A List's visual identity, per CONTEXT.md's List entry: either a curated symbol — its glyph
/// and its background independently tinted from `ListIconColor`'s fixed palette — or a photo
/// the owner took or picked instead. Either way it's purely decorative — identifying the List
/// at a glance — and carries no other meaning.
enum ListIcon: Hashable, Sendable {
    /// An SF Symbol name, picked from `IconPickerModalView.options`.
    case symbol(name: String, iconColor: ListIconColor, backgroundColor: ListIconColor)
    /// A photo taken with the camera or picked from the library, downscaled exactly as a Photo is
    /// (`PhotoDownscale`) and held the same way: its bytes in the `photo` Storage bucket under this
    /// id, uploaded through `PhotoUploads` once the List saves (#105). `backgroundColor` is the
    /// card's, matting the photo, from the same palette a symbol's background comes from.
    case photo(PhotoID, backgroundColor: ListIconColor = .defaultBackgroundColor)
}

extension ListIcon {
    /// The photo icon's id, `nil` for a symbol — what the List flows stage, upload and discard.
    var photoID: PhotoID? {
        if case let .photo(photoID, _) = self { photoID } else { nil }
    }

    /// The colour the List's card takes — a symbol's background, or a photo's mat.
    var backgroundColor: ListIconColor {
        switch self {
        case let .symbol(_, _, backgroundColor), let .photo(_, backgroundColor): backgroundColor
        }
    }
}
