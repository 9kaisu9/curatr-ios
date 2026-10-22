import Foundation

/// Where one Account's staged Photos wait on this device until their uploads are confirmed (#104),
/// one JPEG per Photo named by its id. In Application Support, as `VoiceEntryTranscriptOutbox` is:
/// not a cache the system may purge, and readable after first unlock. A folder per Account, so
/// another Account signed in on this device never sends or shows them, and signing out or Account
/// Deletion erases them with `forget`.
struct StagedPhotoFiles: Sendable {
    static let root = URL.applicationSupportDirectory.appendingPathComponent("StagedPhotos", isDirectory: true)

    private let directory: URL

    init(accountID: AccountID, under root: URL = Self.root) {
        directory = Self.directory(for: accountID, under: root)
    }

    /// Erases every Photo `accountID` has staged on this device, unsent.
    static func forget(_ accountID: AccountID, under root: URL = Self.root) {
        try? FileManager.default.removeItem(at: directory(for: accountID, under: root))
    }

    func write(_ jpeg: Data, for photoID: PhotoID) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try jpeg.write(to: fileURL(for: photoID), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    func remove(_ photoID: PhotoID) {
        try? FileManager.default.removeItem(at: fileURL(for: photoID))
    }

    /// Missing is the normal empty state; a file that can't be read or named is skipped.
    func load() -> [PhotoID: Data] {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        var jpegs: [PhotoID: Data] = [:]
        for file in files where file.pathExtension == "jpg" {
            guard let rawValue = UUID(uuidString: file.deletingPathExtension().lastPathComponent),
                  let jpeg = try? Data(contentsOf: file)
            else { continue }
            jpegs[PhotoID(rawValue: rawValue)] = jpeg
        }
        return jpegs
    }

    private func fileURL(for photoID: PhotoID) -> URL {
        directory.appendingPathComponent(photoID.objectName).appendingPathExtension("jpg")
    }

    private static func directory(for accountID: AccountID, under root: URL) -> URL {
        root.appendingPathComponent(accountID.rawValue.uuidString.lowercased(), isDirectory: true)
    }
}
