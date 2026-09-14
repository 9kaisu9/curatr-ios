import Foundation

/// A List's visual identity, per CONTEXT.md's List entry: either a curated symbol tinted with
/// one of `ListIconColor`'s fixed palette, or a photo the owner took or picked instead. Either
/// way it's purely decorative — identifying the List at a glance — and carries no other meaning.
enum ListIcon: Equatable, Sendable {
    /// An SF Symbol name, picked from `IconPickerModalView.options`, tinted with `color`.
    case symbol(name: String, color: ListIconColor)
    /// A downscaled JPEG, taken with the camera or picked from the photo library.
    case photo(Data)
}
