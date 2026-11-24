import Supabase
import XCTest
@testable import Curatr

/// Spreadsheet Import through `SupabaseEntryRepository` (#250), against a real local Supabase
/// project: `supabase start`, then `supabase db reset` so migrations and `supabase/seed.sql` are
/// applied. Exercise via the `CuratrIntegrationTests` scheme, never `Curatr`'s (#65).
final class SupabaseSpreadsheetImportIntegrationTests: XCTestCase {
    private let ownerID = IntegrationTestSupport.ownerAccountID
    private let listID = SeededEntryFixtures.listID
    private var transactionID: String?
    private var importedIDs: [UUID] = []
    private var originalEntryCap: Int?

    override func tearDown() async throws {
        if let transactionID {
            try await IntegrationTestSupport.serviceRoleClient
                .from("app_store_subscription").delete().eq("original_transaction_id", value: transactionID).execute()
            self.transactionID = nil
        }
        if !importedIDs.isEmpty {
            try await IntegrationTestSupport.serviceRoleClient
                .from("entry").delete().in("id", values: importedIDs).execute()
            importedIDs = []
        }
        if let originalEntryCap {
            try await IntegrationTestSupport.serviceRoleClient
                .from("app_config").update(["entry_cap": originalEntryCap]).eq("id", value: true).execute()
            self.originalEntryCap = nil
        }
    }

    func testTheOwnerWithoutCuratrProIsRefused() async throws {
        let repository = ownerRepository()

        do {
            _ = try await repository.importEntries(drafts("Refused"), to: listID)
            XCTFail("an import without Curatr Pro was saved")
        } catch {
            XCTAssertEqual(error as? EntryRepositoryError, .spreadsheetImportNotAllowed)
        }
    }

    func testTheOwnerWithCuratrProImportsAndUndoRemovesExactlyThoseEntries() async throws {
        try await subscribeOwner()
        let repository = ownerRepository()
        let before = try await repository.load(listID: listID)

        let imported = try await repository.importEntries(drafts("Imported A", "Imported B"), to: listID)
        let afterImport = try await repository.load(listID: listID)

        XCTAssertEqual(afterImport.count, before.count + 2)
        XCTAssertTrue(afterImport.filter { imported.contains($0.id) }.allSatisfy { $0.addedAt != nil })

        try await repository.undoImport(imported, from: listID)
        let afterUndo = try await repository.load(listID: listID)

        XCTAssertEqual(afterUndo.map(\.id), before.map(\.id))
    }

    func testAFilePastTheEntryCeilingIsRefusedWholeAndSavesNothing() async throws {
        try await subscribeOwner()
        let repository = ownerRepository()
        let configRows: [EntryCapRow] = try await IntegrationTestSupport.serviceRoleClient
            .from("app_config").select("entry_cap").execute().value
        originalEntryCap = configRows.first?.entryCap ?? 10000
        let held = try await ownerEntryCount()
        try await IntegrationTestSupport.serviceRoleClient
            .from("app_config").update(["entry_cap": held + 1]).eq("id", value: true).execute()

        let room = try await repository.spreadsheetImportRoom(listID: listID)
        XCTAssertEqual(room, 1)
        do {
            _ = try await repository.importEntries(drafts("One", "Two"), to: listID)
            XCTFail("a file past the ceiling was saved")
        } catch {
            XCTAssertEqual(error as? EntryRepositoryError, .entryCapReached)
        }

        let after = try await ownerEntryCount()
        XCTAssertEqual(after, held)
    }

    private func ownerRepository() -> SupabaseEntryRepository {
        SupabaseEntryRepository(accountSession: IntegrationTestSupport.accountSession(for: ownerID))
    }

    /// Drafts named `names`, remembered for tearDown whether or not they're saved.
    private func drafts(_ names: String...) -> [EntryDraft] {
        names.map { name in
            var draft = EntryDraft()
            draft.setName(name)
            importedIDs.append(draft.id)
            return draft
        }
    }

    /// What `record-subscription` writes once Apple's signature and the token check out.
    private func subscribeOwner() async throws {
        let transactionID = "integration-\(UUID().uuidString)"
        self.transactionID = transactionID
        try await IntegrationTestSupport.serviceRoleClient
            .rpc("record_app_store_subscription", params: [
                "p_account_id": .string(ownerID.uuidString),
                "p_original_transaction_id": .string(transactionID),
                "p_product_id": .string("io.curatr.Curatr.subscription.monthly"),
                "p_environment": .string("Xcode"),
                "p_expires_at": .string(ISO8601DateFormatter().string(from: .now.addingTimeInterval(86_400))),
                "p_grace_period_expires_at": .null,
                "p_revoked_at": .null,
                "p_signed_at": .string(ISO8601DateFormatter().string(from: .now)),
            ] as [String: AnyJSON])
            .execute()
    }

    /// Every live Entry in every List the owner has — what the ceiling counts.
    private func ownerEntryCount() async throws -> Int {
        let response = try await IntegrationTestSupport.serviceRoleClient
            .from("entry")
            .select("id, list!inner(account_id)", head: true, count: .exact)
            .eq("list.account_id", value: ownerID)
            .is("deleted_at", value: nil)
            .execute()
        return response.count ?? 0
    }
}

private struct EntryCapRow: Decodable {
    let entryCap: Int

    enum CodingKeys: String, CodingKey {
        case entryCap = "entry_cap"
    }
}
