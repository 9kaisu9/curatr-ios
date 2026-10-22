import Foundation
import Observation

/// Where a Photo is on its way to Storage, as far as this device knows.
enum PhotoUploadState: Equatable, Sendable {
    /// Taken or picked, waiting for its Entry to be saved before it can upload.
    case staged
    case uploading
    case uploaded
    /// Its Entry saved, but the bytes didn't make it. Only this Photo needs retrying.
    case failed
}

/// Every Photo taken or picked on this device this session, and how far each has got. Lives for
/// the whole signed-in app rather than one screen, because an upload outlives the screen that
/// started it: Add Entry dismisses as soon as the Entry saves, and a Photo still uploading — or one
/// that failed and needs retrying — shows wherever the Entry is opened next.
///
/// The order is fixed by the backend: a Photo's bytes can only be stored once its Entry, and so its
/// `photo` row, exists. So `stage` holds the bytes here, the Entry saves, and only then `upload`
/// sends them. That is what lets an Entry save even when a Photo doesn't (CONTEXT.md, Photo): the
/// Entry never waits on the upload.
///
/// Retry state is deliberately on-device only (#80), but it outlives the app (#104): each staged
/// Photo's bytes are also written to `stagedFiles` until its upload is confirmed, and `resume` sends
/// whatever an earlier launch left there (`StagedPhotoFiles`). One whose Entry never saved is
/// refused by the backend then, and let go.
@MainActor
@Observable
final class PhotoUploads {
    private let store: PhotoStore
    private var states: [PhotoID: PhotoUploadState] = [:]
    /// The downscaled bytes of every Photo staged here, kept after a successful upload too, so a
    /// Photo just taken shows from memory rather than being fetched straight back.
    private var jpegs: [PhotoID: Data] = [:]
    /// `nil` where there's no Account to keep them for — signed out — so nothing is kept past the
    /// session.
    private let stagedFiles: StagedPhotoFiles?
    private var hasResumed = false
    /// Photos `resume` picked up from an earlier launch: the only ones a refusal lets go, since
    /// whether their Entry ever saved isn't known here. A refusal for one staged this session —
    /// its Entry just saved — fails it like any other error, and Retry stays.
    private var resumedPhotoIDs: Set<PhotoID> = []

    init(store: PhotoStore, stagedFiles: StagedPhotoFiles? = nil) {
        self.store = store
        self.stagedFiles = stagedFiles
    }

    /// Holds a downscaled JPEG for a Photo about to be attached to an Entry, and mints its id.
    func stage(_ jpeg: Data) -> PhotoID {
        let photoID = PhotoID()
        jpegs[photoID] = jpeg
        states[photoID] = .staged
        // A write that fails here only costs the Photo its upload if the app also quits before it.
        try? stagedFiles?.write(jpeg, for: photoID)
        return photoID
    }

    /// Sends every Photo an earlier launch staged and never saw uploaded, once per launch. Whether
    /// its Entry saved isn't known here, so each is simply sent: the backend takes the bytes of one
    /// that did and refuses the rest, which are let go. Shown as uploading while it waits its turn.
    func resume() async {
        guard !hasResumed, let stagedFiles else { return }
        hasResumed = true
        let leftOver = stagedFiles.load().filter { states[$0.key] == nil }
        for (photoID, jpeg) in leftOver {
            jpegs[photoID] = jpeg
            states[photoID] = .uploading
            resumedPhotoIDs.insert(photoID)
        }
        for photoID in leftOver.keys {
            await send(photoID)
        }
    }

    /// `nil` for a Photo this device never staged — one already stored, fetched by URL instead.
    func state(of photoID: PhotoID) -> PhotoUploadState? {
        states[photoID]
    }

    func localJPEG(for photoID: PhotoID) -> Data? {
        jpegs[photoID]
    }

    /// Uploads whichever of `photoIDs` are staged here and not yet uploaded, one at a time, after
    /// their Entry has been saved. Anything else in the list — a Photo the Entry already held — is
    /// skipped, so a caller can pass every Photo the Entry holds.
    func upload(_ photoIDs: [PhotoID]) async {
        for photoID in photoIDs where states[photoID] == .staged || states[photoID] == .failed {
            await send(photoID)
        }
    }

    func retry(_ photoID: PhotoID) async {
        guard states[photoID] == .failed else { return }
        await send(photoID)
    }

    /// Forgets Photos staged for an Entry that was never saved with them — Add Entry cancelled, or
    /// a Photo taken and removed again within one edit. A Photo already sent is left alone.
    func discard(_ photoIDs: [PhotoID]) {
        for photoID in photoIDs where states[photoID] == .staged {
            forget(photoID)
        }
    }

    private func send(_ photoID: PhotoID) async {
        guard let jpeg = jpegs[photoID] else { return }
        states[photoID] = .uploading
        do {
            try await store.upload(jpeg, for: photoID)
            states[photoID] = .uploaded
            stagedFiles?.remove(photoID)
        } catch PhotoStoreError.refused where resumedPhotoIDs.contains(photoID) {
            // Nothing claims these bytes, so no retry would ever land.
            forget(photoID)
            return
        } catch {
            states[photoID] = .failed
            return
        }
        await sendThumbnail(of: jpeg, for: photoID)
    }

    private func forget(_ photoID: PhotoID) {
        states[photoID] = nil
        jpegs[photoID] = nil
        stagedFiles?.remove(photoID)
    }

    /// Best effort, after the Photo itself: a thumbnail only makes a Photo quicker to show, and a
    /// Photo without one shows from its full bytes, so a failure here costs nothing to retry for.
    private func sendThumbnail(of jpeg: Data, for photoID: PhotoID) async {
        let thumbnail = await Task.detached(priority: .utility) { PhotoDownscale.thumbnailJPEG(from: jpeg) }.value
        guard let thumbnail else { return }
        try? await store.upload(thumbnail, for: photoID, as: .thumbnail)
    }
}
