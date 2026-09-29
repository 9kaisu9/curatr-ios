import XCTest
@testable import Curatr

/// Runs against a real local Supabase project: `supabase start`, then `supabase db reset` so
/// migrations and `supabase/seed.sql` are applied. Not part of the default fast unit-test run —
/// per #65's Testing Decision, exercise via the `CuratrIntegrationTests` scheme, never `Curatr`'s.
final class SupabaseEntryRepositoryIntegrationTests: XCTestCase {
    private var insertedEntryIDs: [UUID] = []
    private var originalEntryCap: Int?

    override func tearDown() async throws {
        if !insertedEntryIDs.isEmpty {
            try await IntegrationTestSupport.serviceRoleClient
                .from("entry")
                .delete()
                .in("id", values: insertedEntryIDs)
                .execute()
            insertedEntryIDs = []
        }
        if let originalEntryCap {
            try await IntegrationTestSupport.serviceRoleClient
                .from("app_config")
                .update(["entry_cap": originalEntryCap])
                .eq("id", value: true)
                .execute()
            self.originalEntryCap = nil
        }
    }

    func testSavingATypedEntryWritesTheEntryAndEveryFieldValueRow() async throws {
        let repository = SupabaseEntryRepository(
            accountSession: IntegrationTestSupport.accountSession(for: IntegrationTestSupport.ownerAccountID)
        )
        let entry = filledEntry(name: "Padella")
        insertedEntryIDs.append(entry.id)

        let entryID = try await repository.save(entry: entry, to: SeededEntryFixtures.listID)
        XCTAssertEqual(entryID.rawValue, entry.id)

        let entryRows: [EntryRow] = try await IntegrationTestSupport.serviceRoleClient
            .from("entry").select().eq("id", value: entry.id).execute().value
        XCTAssertEqual(entryRows.first?.name, "Padella")
        XCTAssertEqual(entryRows.first?.rating, 9.0)

        let fieldValueRows: [FieldValueRow] = try await IntegrationTestSupport.serviceRoleClient
            .from("field_value").select().eq("entry_id", value: entry.id).execute().value
        // One row per single-valued Field (Cuisine, Price Level, Visited On, Would Return, Notes)
        // plus one row per selected Dietary Tags Option (all three) — Menu Photos (Photo) never
        // gets a row, per #65's scope.
        XCTAssertEqual(fieldValueRows.count, 8)
        XCTAssertEqual(fieldValueRows.filter { $0.textValue != nil }.count, 1)
        XCTAssertEqual(fieldValueRows.filter { $0.fieldOptionId != nil }.count, 4)
    }

    func testRetryingASaveWithTheSameEntryIDIsSafeAndDoesNotDuplicate() async throws {
        let repository = SupabaseEntryRepository(
            accountSession: IntegrationTestSupport.accountSession(for: IntegrationTestSupport.ownerAccountID)
        )
        let entry = filledEntry(name: "Retried Save")
        insertedEntryIDs.append(entry.id)

        _ = try await repository.save(entry: entry, to: SeededEntryFixtures.listID)
        _ = try await repository.save(entry: entry, to: SeededEntryFixtures.listID)

        let entryRows: [EntryRow] = try await IntegrationTestSupport.serviceRoleClient
            .from("entry").select().eq("id", value: entry.id).execute().value
        XCTAssertEqual(entryRows.count, 1)

        let fieldValueRows: [FieldValueRow] = try await IntegrationTestSupport.serviceRoleClient
            .from("field_value").select().eq("entry_id", value: entry.id).execute().value
        XCTAssertEqual(fieldValueRows.count, 8)
    }

    func testReachingTheEntryCapFailsWithEntryCapReached() async throws {
        let configRows: [AppConfigRow] = try await IntegrationTestSupport.serviceRoleClient
            .from("app_config").select().execute().value
        originalEntryCap = configRows.first?.entryCap ?? 10000
        try await IntegrationTestSupport.serviceRoleClient
            .from("app_config").update(["entry_cap": 0]).eq("id", value: true).execute()

        let repository = SupabaseEntryRepository(
            accountSession: IntegrationTestSupport.accountSession(for: IntegrationTestSupport.ownerAccountID)
        )
        let entry = filledEntry(name: "Over Cap")

        do {
            _ = try await repository.save(entry: entry, to: SeededEntryFixtures.listID)
            XCTFail("Expected save to throw .entryCapReached")
        } catch let error as EntryRepositoryError {
            XCTAssertEqual(error, .entryCapReached)
        }

        let entryRows: [EntryRow] = try await IntegrationTestSupport.serviceRoleClient
            .from("entry").select().eq("id", value: entry.id).execute().value
        XCTAssertTrue(entryRows.isEmpty, "a rejected save must leave no partial entry row behind")
    }

    func testADifferentAccountsSaveFailsWithSaveFailedAndWritesNothing() async throws {
        let repository = SupabaseEntryRepository(
            accountSession: IntegrationTestSupport.accountSession(for: IntegrationTestSupport.otherAccountID)
        )
        let entry = filledEntry(name: "Intruder")

        do {
            _ = try await repository.save(entry: entry, to: SeededEntryFixtures.listID)
            XCTFail("Expected save to throw .saveFailed")
        } catch let error as EntryRepositoryError {
            XCTAssertEqual(error, .saveFailed)
        }

        let entryRows: [EntryRow] = try await IntegrationTestSupport.serviceRoleClient
            .from("entry").select().eq("id", value: entry.id).execute().value
        XCTAssertTrue(entryRows.isEmpty)
    }

    /// An `EntryDraft` against the seeded Schema with a value set for every Field Type but Photo
    /// (never persisted, per #65's scope) — Cuisine picks its first live Option, Dietary Tags
    /// selects every Option it has.
    private func filledEntry(name: String) -> EntryDraft {
        var entry = EntryDraft(schema: SeededEntryFixtures.schema)
        entry.setName(name)
        entry.setRating(9.0)
        for field in SeededEntryFixtures.schema.fields {
            switch field.type {
            case .text:
                entry.setFieldValue(.text("Great food"), for: field.id)
            case .number:
                entry.setFieldValue(.number(3), for: field.id)
            case .date:
                entry.setFieldValue(.date(Date(timeIntervalSince1970: 1_758_326_400)), for: field.id)
            case .boolean:
                entry.setFieldValue(.boolean(true), for: field.id)
            case .singleSelect:
                entry.setFieldValue(.singleSelect(field.options.first(where: { !$0.retired })!.id), for: field.id)
            case .multiSelect:
                entry.setFieldValue(.multiSelect(field.options.map(\.id)), for: field.id)
            case .photo:
                break
            }
        }
        return entry
    }
}

private struct EntryRow: Decodable {
    let id: UUID
    let name: String
    let rating: Double?
}

private struct FieldValueRow: Decodable {
    let fieldId: UUID
    let fieldOptionId: UUID?
    let textValue: String?
    let numberValue: Double?
    let dateValue: String?
    let booleanValue: Bool?

    enum CodingKeys: String, CodingKey {
        case fieldId = "field_id"
        case fieldOptionId = "field_option_id"
        case textValue = "text_value"
        case numberValue = "number_value"
        case dateValue = "date_value"
        case booleanValue = "boolean_value"
    }
}

private struct AppConfigRow: Decodable {
    let entryCap: Int

    enum CodingKeys: String, CodingKey {
        case entryCap = "entry_cap"
    }
}
