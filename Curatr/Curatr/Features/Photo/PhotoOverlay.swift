/// What `PhotoImage` shows over a Photo's picture.
///
/// This device's own upload comes first: progress while it sends, Retry once it failed (CONTEXT.md,
/// Photo). A Photo nobody can retry — its bytes never reached Storage, and no device here holds
/// them — shows as "didn't upload" instead of an empty tile, but only where it can be removed (#149).
/// Elsewhere it keeps the plain placeholder: a Watcher can't tell a missing Photo from a List they
/// no longer see, and couldn't do anything about it.
///
/// A Photo uploading from another device right now looks the same from here until it lands; the
/// tile shows it the next time it appears.
enum PhotoOverlay: Equatable {
    case none
    case uploading
    case retry
    case notUploaded

    init(uploadState: PhotoUploadState?, lookup: PhotoLookup?, isRemovable: Bool) {
        switch uploadState {
        case .uploading:
            self = .uploading
        case .failed:
            self = .retry
        case .staged, .uploaded:
            self = .none
        case nil:
            self = isRemovable && lookup == .notStored ? .notUploaded : .none
        }
    }
}
