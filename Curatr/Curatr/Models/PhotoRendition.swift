import Foundation

/// Which of a Photo's two stored copies: its bytes as `PhotoDownscale` sends them, or the small
/// thumbnail made from them for the tiles every Photo shows in. Both live in the `photo` bucket,
/// and the backend treats the thumbnail as its Photo's in every respect — who may write it, who may
/// see it, and its deletion with the Photo (`20261015120000_photo_thumbnail.sql`).
enum PhotoRendition: Hashable, Sendable {
    case full
    case thumbnail

    /// The object's name in the `photo` bucket. The thumbnail's suffix is the one the backend's
    /// `photo_id_for_object` reads a Photo's id back out of.
    /// How `sign-photo-urls` names this copy in a request.
    var wireName: String {
        switch self {
        case .full: "full"
        case .thumbnail: "thumbnail"
        }
    }

    func objectName(for photoID: PhotoID) -> String {
        switch self {
        case .full: photoID.objectName
        case .thumbnail: photoID.objectName + ".thumb"
        }
    }
}
