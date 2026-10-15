import Supabase
import XCTest
@testable import Curatr

/// Runs against a real local Supabase project: `supabase start`, then `supabase db reset` so
/// migrations and `supabase/seed.sql` are applied. Not part of the default fast unit-test run —
/// exercise via the `CuratrIntegrationTests` scheme, never `Curatr`'s.
///
/// #98 end to end: a transcript the on-device fallback queued drains into `voice_entry_transcript`
/// against its authoring Account, once, and leaves the device once it has.
final class SupabaseVoiceEntryTranscriptStoreIntegrationTests: XCTestCase {
    private let author = AccountID(rawValue: IntegrationTestSupport.ownerAccountID)
    private var savedIDs: [UUID] = []
    private var fileURL: URL!

    override func setUp() {
        fileURL = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathExtension("json")
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: fileURL)
        if !savedIDs.isEmpty {
            try await IntegrationTestSupport.serviceRoleClient
                .from("voice_entry_transcript")
                .delete()
                .in("id", values: savedIDs)
                .execute()
            savedIDs = []
        }
    }

    func testADrainedTranscriptIsStoredAgainstItsAuthorAndLeavesTheDevice() async throws {
        let outbox = VoiceEntryTranscriptOutbox(fileURL: fileURL)
        let transcribedAt = Date(timeIntervalSince1970: 1_790_000_000)
        try await outbox.enqueue("Great pasta at Padella", for: author, transcribedAt: transcribedAt)
        let queuedBeforeDrain = await outbox.queued()
        let queuedID = try XCTUnwrap(queuedBeforeDrain.first?.id)
        savedIDs.append(queuedID)

        await outbox.drain(for: author, to: makeStore(for: author))

        let rows = try await storedRows(id: queuedID)
        XCTAssertEqual(rows.map(\.accountID), [author.rawValue])
        XCTAssertEqual(rows.map(\.transcript), ["Great pasta at Padella"])
        XCTAssertEqual(rows.first?.createdAt.timeIntervalSince1970 ?? 0, 1_790_000_000, accuracy: 0.001)
        let remaining = await outbox.queued()
        XCTAssertTrue(remaining.isEmpty)
    }

    /// The device sent it, then was terminated before forgetting it, so the next drain sends it
    /// again.
    func testATranscriptSentTwiceIsStoredOnce() async throws {
        let queued = QueuedVoiceEntryTranscript(
            id: UUID(),
            accountID: author,
            transcript: "Great pasta at Padella",
            transcribedAt: .now
        )
        savedIDs.append(queued.id)
        let store = makeStore(for: author)

        try await store.save(queued)
        try await store.save(queued)

        let rows = try await storedRows(id: queued.id)
        XCTAssertEqual(rows.count, 1)
    }

    /// The table's own `select_own` policy, read through the author's session, is what makes the
    /// row "theirs" from the app's side — so assert it from there too.
    func testTheAuthorCanReadTheirDrainedTranscriptAndNobodyElseCan() async throws {
        let queued = QueuedVoiceEntryTranscript(id: UUID(), accountID: author, transcript: "mine", transcribedAt: .now)
        savedIDs.append(queued.id)
        try await makeStore(for: author).save(queued)

        let asAuthor = try await rowsVisible(to: IntegrationTestSupport.ownerAccountID, id: queued.id)
        let asOther = try await rowsVisible(to: IntegrationTestSupport.otherAccountID, id: queued.id)

        XCTAssertEqual(asAuthor, 1)
        XCTAssertEqual(asOther, 0)
    }

    private func makeStore(for accountID: AccountID) -> SupabaseVoiceEntryTranscriptStore {
        SupabaseVoiceEntryTranscriptStore(
            accountSession: IntegrationTestSupport.accountSession(for: accountID.rawValue)
        )
    }

    private func storedRows(id: UUID) async throws -> [StoredTranscript] {
        try await rows(id: id, readBy: IntegrationTestSupport.serviceRoleClient)
    }

    /// Read through `accountID`'s own session, so RLS decides what comes back.
    private func rowsVisible(to accountID: UUID, id: UUID) async throws -> Int {
        let session = IntegrationTestSupport.accountSession(for: accountID)
        let client = SupabaseClient(
            supabaseURL: SupabaseConfig.url,
            supabaseKey: SupabaseConfig.anonKey,
            options: SupabaseClientOptions(auth: .init(accessToken: { try await session.accessToken() }))
        )
        return try await rows(id: id, readBy: client).count
    }

    private func rows(id: UUID, readBy client: SupabaseClient) async throws -> [StoredTranscript] {
        try await client
            .from("voice_entry_transcript")
            .select("account_id, transcript, created_at")
            .eq("id", value: id)
            .execute()
            .value
    }
}

private struct StoredTranscript: Decodable {
    let accountID: UUID
    let transcript: String
    let createdAt: Date

    enum CodingKeys: String, CodingKey {
        case accountID = "account_id"
        case transcript
        case createdAt = "created_at"
    }
}
