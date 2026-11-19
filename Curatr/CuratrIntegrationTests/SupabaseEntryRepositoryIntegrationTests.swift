import XCTest
@testable import Curatr

/// Runs against a real local Supabase project: `supabase start`, then `supabase db reset` so
/// migrations and `supabase/seed.sql` are applied. Not part of the default fast unit-test run —
/// per #65's Testing Decision, exercise via the `CuratrIntegrationTests` scheme, never `Curatr`'s.
final class SupabaseEntryRepositoryIntegrationTests: XCTestCase {
    private var insertedEntryIDs: [UUID] = []
    private var originalEntryCap: Int?
    private var didSwitchPlacesOn = false
    private var didGrantOtherAccount = false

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
        if didSwitchPlacesOn {
            try await setSeededListPlacesEnabled(false)
            didSwitchPlacesOn = false
        }
        if didGrantOtherAccount {
            try await IntegrationTestSupport.serviceRoleClient
                .from("list_grant")
                .delete()
                .eq("list_id", value: SeededEntryFixtures.listID.rawValue)
                .eq("account_id", value: IntegrationTestSupport.otherAccountID)
                .execute()
            didGrantOtherAccount = false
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

    // MARK: Load, update, delete (#84)

    func testLoadingAListReturnsASavedEntryWithItsValues() async throws {
        let repository = ownerRepository()
        let entry = filledEntry(name: "Loaded Back")
        insertedEntryIDs.append(entry.id)
        _ = try await repository.save(entry: entry, to: SeededEntryFixtures.listID)

        let loaded = try await repository.load(listID: SeededEntryFixtures.listID)

        let match = try XCTUnwrap(loaded.first { $0.id.rawValue == entry.id })
        // The date added is the server's: it's there, and otherwise the Entry is as saved.
        XCTAssertNotNil(match.addedAt)
        var expected = Entry(draft: entry)
        expected.addedAt = match.addedAt
        XCTAssertEqual(match, expected)
    }

    func testUpdatingAnEntryReplacesItsValuesAndTheNextLoadShowsThem() async throws {
        let repository = ownerRepository()
        var entry = filledEntry(name: "Before Edit")
        insertedEntryIDs.append(entry.id)
        _ = try await repository.save(entry: entry, to: SeededEntryFixtures.listID)
        let notesID = try XCTUnwrap(SeededEntryFixtures.schema.fields.first { $0.type == .text }?.id)
        let priceID = try XCTUnwrap(SeededEntryFixtures.schema.fields.first { $0.type == .number }?.id)

        entry.setName("After Edit")
        entry.setRating(nil)
        entry.setFieldValue(nil, for: notesID)
        entry.setFieldValue(.number(4), for: priceID)
        try await repository.update(entry: entry)

        let loaded = try await repository.load(listID: SeededEntryFixtures.listID)
        let match = try XCTUnwrap(loaded.first { $0.id.rawValue == entry.id })
        XCTAssertEqual(match.name, "After Edit")
        XCTAssertNil(match.rating)
        XCTAssertNil(match.fieldValues[notesID])
        XCTAssertEqual(match.fieldValues[priceID], .number(4))
        // The date added is the server's: it's there, and otherwise the Entry is as saved.
        XCTAssertNotNil(match.addedAt)
        var expected = Entry(draft: entry)
        expected.addedAt = match.addedAt
        XCTAssertEqual(match, expected)
    }

    func testDeletingAnEntryRemovesItFromTheListButKeepsTheRow() async throws {
        let repository = ownerRepository()
        let entry = filledEntry(name: "To Delete")
        insertedEntryIDs.append(entry.id)
        let entryID = try await repository.save(entry: entry, to: SeededEntryFixtures.listID)

        try await repository.delete(entryID: entryID)

        let loaded = try await repository.load(listID: SeededEntryFixtures.listID)
        XCTAssertFalse(loaded.contains { $0.id == entryID })
        let rows: [DeletedEntryRow] = try await IntegrationTestSupport.serviceRoleClient
            .from("entry").select("deleted_at").eq("id", value: entry.id).execute().value
        XCTAssertEqual(rows.count, 1, "a soft delete keeps the row")
        XCTAssertNotNil(rows.first?.deletedAt)
    }

    func testADeletedEntryCannotBeUpdated() async throws {
        let repository = ownerRepository()
        let entry = filledEntry(name: "Deleted Then Edited")
        insertedEntryIDs.append(entry.id)
        let entryID = try await repository.save(entry: entry, to: SeededEntryFixtures.listID)
        try await repository.delete(entryID: entryID)

        do {
            try await repository.update(entry: entry)
            XCTFail("Expected update to throw .entryNotFound")
        } catch let error as EntryRepositoryError {
            XCTAssertEqual(error, .entryNotFound)
        }
    }

    func testADifferentAccountCanNeitherLoadNorUpdateNorDeleteTheOwnersEntries() async throws {
        let entry = filledEntry(name: "Owner Only")
        insertedEntryIDs.append(entry.id)
        let entryID = try await ownerRepository().save(entry: entry, to: SeededEntryFixtures.listID)
        let intruder = SupabaseEntryRepository(
            accountSession: IntegrationTestSupport.accountSession(for: IntegrationTestSupport.otherAccountID)
        )

        let loaded = try await intruder.load(listID: SeededEntryFixtures.listID)
        XCTAssertTrue(loaded.isEmpty)

        var hijacked = entry
        hijacked.setName("Hijacked")
        do {
            try await intruder.update(entry: hijacked)
            XCTFail("Expected update to throw .entryNotFound")
        } catch let error as EntryRepositoryError {
            XCTAssertEqual(error, .entryNotFound)
        }
        do {
            try await intruder.delete(entryID: entryID)
            XCTFail("Expected delete to throw .entryNotFound")
        } catch let error as EntryRepositoryError {
            XCTAssertEqual(error, .entryNotFound)
        }

        let ownersView = try await ownerRepository().load(listID: SeededEntryFixtures.listID)
        XCTAssertEqual(ownersView.first { $0.id == entryID }?.name, "Owner Only")
    }

    func testAJustSavedEntryIsTheOwnersMostRecentAndNobodyElses() async throws {
        let entry = filledEntry(name: "Most Recent")
        insertedEntryIDs.append(entry.id)
        _ = try await ownerRepository().save(entry: entry, to: SeededEntryFixtures.listID)

        let recent = try await ownerRepository().loadRecent(limit: 5)
        XCTAssertEqual(recent.first, RecentEntry(listID: SeededEntryFixtures.listID, entry: Entry(draft: entry)))

        let intruder = SupabaseEntryRepository(
            accountSession: IntegrationTestSupport.accountSession(for: IntegrationTestSupport.otherAccountID)
        )
        let intrudersRecent = try await intruder.loadRecent(limit: 50)
        XCTAssertFalse(intrudersRecent.contains { $0.id.rawValue == entry.id })
    }

    func testAPlaceIsSavedChangedAndClearedAndEachLoadShowsIt() async throws {
        try await setSeededListPlacesEnabled(true)
        didSwitchPlacesOn = true
        let schema = SchemaDraft(fields: SeededEntryFixtures.schema.fields, placesEnabled: true)
        let repository = ownerRepository()
        let padella = Place(latitude: 51.5055, longitude: -0.0904, name: "Padella", address: "6 Southwark St, London")
        var entry = EntryDraft(schema: schema)
        entry.setName("Padella")
        entry.setPlace(padella)
        insertedEntryIDs.append(entry.id)

        _ = try await repository.save(entry: entry, to: SeededEntryFixtures.listID)
        var loaded = try await repository.load(listID: SeededEntryFixtures.listID).first { $0.id.rawValue == entry.id }
        XCTAssertEqual(loaded?.place, padella)

        var edit = EntryDraft(entry: try XCTUnwrap(loaded), schema: schema)
        let viewpoint = Place(latitude: 51.5, longitude: -0.1, name: nil, address: nil)
        edit.setPlace(viewpoint)
        try await repository.update(entry: edit)
        loaded = try await repository.load(listID: SeededEntryFixtures.listID).first { $0.id.rawValue == entry.id }
        XCTAssertEqual(loaded?.place, viewpoint)

        edit.setPlace(nil)
        try await repository.update(entry: edit)
        loaded = try await repository.load(listID: SeededEntryFixtures.listID).first { $0.id.rawValue == entry.id }
        XCTAssertNil(loaded?.place)
    }

    func testAnEditMadeWithPlacesOffKeepsTheStoredPlace() async throws {
        try await setSeededListPlacesEnabled(true)
        didSwitchPlacesOn = true
        let repository = ownerRepository()
        var entry = EntryDraft(schema: SchemaDraft(fields: SeededEntryFixtures.schema.fields, placesEnabled: true))
        entry.setName("Padella")
        entry.setPlace(Place(latitude: 51.5055, longitude: -0.0904, name: "Padella", address: nil))
        insertedEntryIDs.append(entry.id)
        _ = try await repository.save(entry: entry, to: SeededEntryFixtures.listID)

        let stale = EntryDraft(
            entry: Entry(draft: entry),
            schema: SchemaDraft(fields: SeededEntryFixtures.schema.fields, placesEnabled: false)
        )
        try await repository.update(entry: stale)

        let loaded = try await repository.load(listID: SeededEntryFixtures.listID).first { $0.id.rawValue == entry.id }
        XCTAssertEqual(loaded?.place?.name, "Padella")
    }

    // MARK: Favorite (#192)

    func testTheMarkIsSavedAndToggledWithoutCountingAsAnEdit() async throws {
        let repository = ownerRepository()
        var entry = filledEntry(name: "Bao")
        entry.setFavorite(true)
        insertedEntryIDs.append(entry.id)
        let entryID = try await repository.save(entry: entry, to: SeededEntryFixtures.listID)
        var loaded = try await repository.load(listID: SeededEntryFixtures.listID).first { $0.id == entryID }
        XCTAssertEqual(loaded?.isFavorite, true)
        let editedAt = try await updatedAt(entryID)

        try await repository.setFavorite(entryID: entryID, isFavorite: false)

        loaded = try await repository.load(listID: SeededEntryFixtures.listID).first { $0.id == entryID }
        XCTAssertEqual(loaded?.isFavorite, false)
        let editedAtAfterToggle = try await updatedAt(entryID)
        XCTAssertEqual(editedAtAfterToggle, editedAt)

        var edit = EntryDraft(entry: try XCTUnwrap(loaded), schema: SeededEntryFixtures.schema)
        edit.setFavorite(true)
        try await repository.update(entry: edit)
        loaded = try await repository.load(listID: SeededEntryFixtures.listID).first { $0.id == entryID }
        XCTAssertEqual(loaded?.isFavorite, true)
    }

    func testAnEditGrantHolderCanSetTheMarkAndAViewGrantHolderCannot() async throws {
        let entry = filledEntry(name: "Shared Bao")
        insertedEntryIDs.append(entry.id)
        let entryID = try await ownerRepository().save(entry: entry, to: SeededEntryFixtures.listID)
        let grantHolder = SupabaseEntryRepository(
            accountSession: IntegrationTestSupport.accountSession(for: IntegrationTestSupport.otherAccountID)
        )

        try await grant(.edit)
        try await grantHolder.setFavorite(entryID: entryID, isFavorite: true)

        try await grant(.view)
        do {
            try await grantHolder.setFavorite(entryID: entryID, isFavorite: false)
            XCTFail("Expected setFavorite to throw .entryNotFound")
        } catch let error as EntryRepositoryError {
            XCTAssertEqual(error, .entryNotFound)
        }

        let seenByViewer = try await grantHolder.load(listID: SeededEntryFixtures.listID).first { $0.id == entryID }
        XCTAssertEqual(seenByViewer?.isFavorite, true)
    }

    func testAnAccountWithNoAccessCannotSetTheMark() async throws {
        let entry = filledEntry(name: "Owner Only Bao")
        insertedEntryIDs.append(entry.id)
        let entryID = try await ownerRepository().save(entry: entry, to: SeededEntryFixtures.listID)
        let intruder = SupabaseEntryRepository(
            accountSession: IntegrationTestSupport.accountSession(for: IntegrationTestSupport.otherAccountID)
        )

        do {
            try await intruder.setFavorite(entryID: entryID, isFavorite: true)
            XCTFail("Expected setFavorite to throw .entryNotFound")
        } catch let error as EntryRepositoryError {
            XCTAssertEqual(error, .entryNotFound)
        }
    }

    private enum GrantPermission: String {
        case view
        case edit
    }

    /// Gives the other seeded Account `permission` on the seeded List, in place of any it held.
    private func grant(_ permission: GrantPermission) async throws {
        try await IntegrationTestSupport.serviceRoleClient
            .from("list_grant")
            .upsert(
                [
                    "list_id": SeededEntryFixtures.listID.rawValue.uuidString,
                    "account_id": IntegrationTestSupport.otherAccountID.uuidString,
                    "permission": permission.rawValue,
                ],
                onConflict: "list_id,account_id"
            )
            .execute()
        didGrantOtherAccount = true
    }

    private func updatedAt(_ entryID: EntryID) async throws -> String? {
        let rows: [UpdatedAtRow] = try await IntegrationTestSupport.serviceRoleClient
            .from("entry").select("updated_at").eq("id", value: entryID.rawValue).execute().value
        return rows.first?.updatedAt
    }

    private func setSeededListPlacesEnabled(_ isEnabled: Bool) async throws {
        try await IntegrationTestSupport.serviceRoleClient
            .from("list")
            .update(["places_enabled": isEnabled])
            .eq("id", value: SeededEntryFixtures.listID.rawValue)
            .execute()
    }

    private func ownerRepository() -> SupabaseEntryRepository {
        SupabaseEntryRepository(
            accountSession: IntegrationTestSupport.accountSession(for: IntegrationTestSupport.ownerAccountID)
        )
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

private struct DeletedEntryRow: Decodable {
    let deletedAt: String?

    enum CodingKeys: String, CodingKey {
        case deletedAt = "deleted_at"
    }
}

private struct UpdatedAtRow: Decodable {
    let updatedAt: String

    enum CodingKeys: String, CodingKey {
        case updatedAt = "updated_at"
    }
}
