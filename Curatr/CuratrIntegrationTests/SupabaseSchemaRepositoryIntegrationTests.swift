import Foundation
import Supabase
import XCTest
@testable import Curatr

/// Runs against a real local Supabase project: `supabase start`, then `supabase db reset` so
/// migrations and `supabase/seed.sql` are applied. Not part of the default fast unit-test run —
/// exercise via the `CuratrIntegrationTests` scheme, never `Curatr`'s.
///
/// What this covers that `schema_rpcs.test.sql` doesn't: the Swift side of the round trip. The SQL
/// suite proves the RPCs behave; these prove a `SchemaDraft` that goes out through
/// `SupabaseSchemaRepository` comes back as the same `SchemaDraft`, encoding and all — the seam
/// where a mis-spelled Postgres argument name or an un-converted Field Type would otherwise hide.
final class SupabaseSchemaRepositoryIntegrationTests: XCTestCase {
    /// Lists created by a test, torn down afterwards. `list`'s cascades take their Fields, Options
    /// and Entries with them.
    private var createdListIDs: [UUID] = []

    private var ownerRepository: SupabaseSchemaRepository {
        SupabaseSchemaRepository(
            accountSession: IntegrationTestSupport.accountSession(for: IntegrationTestSupport.ownerAccountID)
        )
    }

    override func tearDown() async throws {
        if !createdListIDs.isEmpty {
            try await IntegrationTestSupport.serviceRoleClient
                .from("list")
                .delete()
                .in("id", values: createdListIDs)
                .execute()
            createdListIDs = []
        }
    }

    func testCreatingAListPersistsItsIdentityAndItsWholeSchema() async throws {
        let repository = ownerRepository
        let details = ListDetails(
            name: "Coffee",
            description: "Where to sit and work",
            visibility: .public,
            icon: .symbol(name: "cup.and.saucer"),
            fontColor: .orange
        )

        let listID = try await repository.create(list: details, schema: Self.newListSchema)
        createdListIDs.append(listID.rawValue)

        let loadedDetails = try await repository.loadListDetails(listID: listID)
        XCTAssertEqual(loadedDetails, details)

        let loadedSchema = try await repository.load(listID: listID)
        XCTAssertEqual(loadedSchema.fields.map(\.name), ["Roast", "Wifi", "Price"])
        XCTAssertEqual(loadedSchema.fields.map(\.type), [.singleSelect, .boolean, .number])
        XCTAssertEqual(loadedSchema.fields[0].options.map(\.name), ["Light", "Dark"])
        XCTAssertEqual(loadedSchema.fields[2].lowerBound, 1)
        XCTAssertEqual(loadedSchema.fields[2].upperBound, 4)
        XCTAssertTrue(loadedSchema.ratingEnabled)
        XCTAssertFalse(loadedSchema.ratingRequired)
    }

    func testSavingASchemaPersistsAdditionsRenamesReordersAndTheRatingToggle() async throws {
        let repository = ownerRepository
        let listID = try await repository.create(list: ListDetails(name: "Coffee"), schema: Self.newListSchema)
        createdListIDs.append(listID.rawValue)

        var draft = try await repository.load(listID: listID)
        var renamed = draft.fields[1]
        renamed.name = "Has Wifi"
        draft.updateField(renamed)
        draft.moveField(from: 2, to: 0)
        let addedFieldID = draft.addField(type: .date)
        var added = draft.fields.last!
        added.name = "Last Visited"
        draft.updateField(added)
        draft.setRatingRequired(true)

        try await repository.save(schema: draft, for: listID)

        let reloaded = try await repository.load(listID: listID)
        XCTAssertEqual(reloaded.fields.map(\.name), ["Price", "Roast", "Has Wifi", "Last Visited"])
        XCTAssertEqual(reloaded.fields.map(\.position), [0, 1, 2, 3])
        XCTAssertEqual(reloaded.fields.last?.id, addedFieldID)
        XCTAssertTrue(reloaded.ratingRequired)
    }

    func testLoadFillsInHasValuesInUseAndMissingCountFromRealEntries() async throws {
        let repository = ownerRepository
        let listID = try await repository.create(list: ListDetails(name: "Coffee"), schema: Self.newListSchema)
        createdListIDs.append(listID.rawValue)

        let schema = try await repository.load(listID: listID)
        let roast = schema.fields[0]
        let entryRepository = SupabaseEntryRepository(
            accountSession: IntegrationTestSupport.accountSession(for: IntegrationTestSupport.ownerAccountID)
        )
        // Two Entries, one of which picks the first Roast Option and leaves everything else unset.
        var filled = EntryDraft(schema: schema)
        filled.setName("Prufrock")
        filled.setFieldValue(.singleSelect(roast.options[0].id), for: roast.id)
        _ = try await entryRepository.save(entry: filled, to: listID)
        var empty = EntryDraft(schema: schema)
        empty.setName("Unrated")
        _ = try await entryRepository.save(entry: empty, to: listID)

        let reloaded = try await repository.load(listID: listID)
        XCTAssertTrue(reloaded.fields[0].hasValues, "Roast has been written to")
        XCTAssertFalse(reloaded.fields[1].hasValues, "Wifi has not")
        XCTAssertEqual(reloaded.fields[0].missingCount, 1, "one of the two Entries has no Roast")
        XCTAssertEqual(reloaded.fields[1].missingCount, 2)
        XCTAssertEqual(reloaded.fields[0].options.map(\.inUse), [true, false])
    }

    func testSavingListDetailsLeavesTheSchemaAloneAndViceVersa() async throws {
        // ADR-0008: one screen, two concepts. Each save path must not reach into the other's.
        let repository = ownerRepository
        let listID = try await repository.create(
            list: ListDetails(name: "Coffee", description: "Original", icon: .symbol(name: "cup.and.saucer"), fontColor: .orange),
            schema: Self.newListSchema
        )
        createdListIDs.append(listID.rawValue)

        try await repository.saveListDetails(
            ListDetails(name: "Coffee Shops", description: "Rewritten", visibility: .public, icon: nil),
            for: listID
        )

        let details = try await repository.loadListDetails(listID: listID)
        XCTAssertEqual(details.name, "Coffee Shops")
        XCTAssertEqual(details.description, "Rewritten")
        XCTAssertEqual(details.visibility, .public)
        XCTAssertNil(details.icon, "a cleared icon must actually clear, not be omitted from the update")
        let schemaAfterDetailsSave = try await repository.load(listID: listID)
        XCTAssertEqual(schemaAfterDetailsSave.fields.count, 3)

        var draft = try await repository.load(listID: listID)
        draft.deleteField(try XCTUnwrap(draft.fields.dropFirst().first, "loaded \(draft.fields.count) Fields").id)
        try await repository.save(schema: draft, for: listID)

        let detailsAfterSchemaSave = try await repository.loadListDetails(listID: listID)
        XCTAssertEqual(detailsAfterSchemaSave.name, "Coffee Shops")
        XCTAssertEqual(detailsAfterSchemaSave.visibility, .public)
    }

    func testAWritingStyleIsKeptFromCreatingAListThroughSavesOfEitherKind() async throws {
        let repository = ownerRepository
        let listID = try await repository.create(
            list: ListDetails(name: "Journal", writingStyle: .writtenUp),
            schema: Self.newListSchema
        )
        createdListIDs.append(listID.rawValue)

        var loaded = try await repository.loadListDetails(listID: listID)
        XCTAssertEqual(loaded.writingStyle, .writtenUp)
        let owned = try await repository.loadOwnedLists()
        XCTAssertEqual(owned.first { $0.id == listID }?.details.writingStyle, .writtenUp)

        // ADR-0008: a Schema save doesn't reach it.
        try await repository.save(schema: try await repository.load(listID: listID), for: listID)
        loaded = try await repository.loadListDetails(listID: listID)
        XCTAssertEqual(loaded.writingStyle, .writtenUp)

        loaded.writingStyle = .justTheFacts
        try await repository.saveListDetails(loaded, for: listID)
        let changed = try await repository.loadListDetails(listID: listID)
        XCTAssertEqual(changed.writingStyle, .justTheFacts)
    }

    func testDeletingAFieldSoftDeletesItRatherThanDestroyingItsValues() async throws {
        let repository = ownerRepository
        let listID = try await repository.create(list: ListDetails(name: "Coffee"), schema: Self.newListSchema)
        createdListIDs.append(listID.rawValue)

        var schema = try await repository.load(listID: listID)
        let roast = try XCTUnwrap(schema.fields.first, "loaded \(schema.fields.count) Fields")
        let entryRepository = SupabaseEntryRepository(
            accountSession: IntegrationTestSupport.accountSession(for: IntegrationTestSupport.ownerAccountID)
        )
        var entry = EntryDraft(schema: schema)
        entry.setName("Prufrock")
        entry.setFieldValue(.singleSelect(roast.options[0].id), for: roast.id)
        _ = try await entryRepository.save(entry: entry, to: listID)

        schema.deleteField(roast.id)
        try await repository.save(schema: schema, for: listID)

        let remaining = try await repository.load(listID: listID)
        XCTAssertEqual(remaining.fields.map(\.name), ["Wifi", "Price"])

        // ADR-0002: the stored value is untouched, and its Field row is retained so it stays
        // self-describing.
        let rows: [FieldValueCountRow] = try await IntegrationTestSupport.serviceRoleClient
            .from("field_value").select("id").eq("field_id", value: roast.id).execute().value
        XCTAssertEqual(rows.count, 1)
    }

    func testRestoringAnOptionOverALiveTwinMergesTheTwinsEntriesIntoIt() async throws {
        let repository = ownerRepository
        let listID = try await repository.create(list: ListDetails(name: "Coffee"), schema: Self.newListSchema)
        createdListIDs.append(listID.rawValue)

        let entryRepository = SupabaseEntryRepository(
            accountSession: IntegrationTestSupport.accountSession(for: IntegrationTestSupport.ownerAccountID)
        )
        var schema = try await repository.load(listID: listID)
        let roast = try XCTUnwrap(schema.fields.first, "loaded \(schema.fields.count) Fields")
        let originalLightID = try XCTUnwrap(roast.options.first, "loaded \(roast.options.count) Options").id

        // An Entry holds "Light"; the owner then retires it and adds a new Option of the same name,
        // which a second Entry picks up.
        var first = EntryDraft(schema: schema)
        first.setName("Prufrock")
        first.setFieldValue(.singleSelect(originalLightID), for: roast.id)
        _ = try await entryRepository.save(entry: first, to: listID)

        schema.retireOption(originalLightID)
        var withTwin = schema.fields[0]
        let twin = FieldOptionDraft(name: "Light")
        withTwin.options.append(twin)
        schema.updateField(withTwin)
        try await repository.save(schema: schema, for: listID)

        var second = EntryDraft(schema: try await repository.load(listID: listID))
        second.setName("Monmouth")
        second.setFieldValue(.singleSelect(twin.id), for: roast.id)
        _ = try await entryRepository.save(entry: second, to: listID)

        // Restoring merges: the twin is absorbed and its Entry moves to the restored Option.
        var restoring = try await repository.load(listID: listID)
        restoring.restoreOption(originalLightID)
        XCTAssertFalse(restoring.fields[0].options.contains { $0.id == twin.id }, "the draft drops the twin")
        try await repository.save(schema: restoring, for: listID)

        let reloaded = try await repository.load(listID: listID)
        XCTAssertEqual(reloaded.fields[0].options.map(\.name), ["Light", "Dark"])
        XCTAssertEqual(reloaded.fields[0].options[0].id, originalLightID)
        XCTAssertFalse(reloaded.fields[0].options[0].retired)

        let rows: [FieldValueCountRow] = try await IntegrationTestSupport.serviceRoleClient
            .from("field_value").select("id").eq("field_option_id", value: originalLightID).execute().value
        XCTAssertEqual(rows.count, 2, "both Entries now point at the restored Option")
    }

    func testAnotherAccountCannotLoadOrSaveTheSeededList() async throws {
        let intruder = SupabaseSchemaRepository(
            accountSession: IntegrationTestSupport.accountSession(for: IntegrationTestSupport.otherAccountID)
        )
        let listID = SeededEntryFixtures.listID

        await assertThrowsListNotFound { _ = try await intruder.load(listID: listID) }
        await assertThrowsListNotFound { _ = try await intruder.loadListDetails(listID: listID) }
        await assertThrowsListNotFound { try await intruder.save(schema: SchemaDraft(), for: listID) }
        await assertThrowsListNotFound {
            try await intruder.saveListDetails(ListDetails(name: "Stolen"), for: listID)
        }

        // The rejection has to leave the List exactly as it was, not half-applied.
        let owner = ownerRepository
        let untouchedDetails = try await owner.loadListDetails(listID: listID)
        let untouchedSchema = try await owner.load(listID: listID)
        XCTAssertEqual(untouchedDetails.name, "Restaurants")
        XCTAssertEqual(untouchedSchema.fields.count, 7)
    }

    /// The token itself is owner-only and the app never reads it yet (#89's page will), so it's
    /// checked here through the service role.
    func testAShareLinkComesAndGoesWithVisibilityAndRegeneratingReplacesIt() async throws {
        let repository = ownerRepository
        let listID = try await repository.create(list: ListDetails(name: "Coffee"), schema: SchemaDraft())
        createdListIDs.append(listID.rawValue)
        let noLink = try await shareLinkToken(for: listID)
        XCTAssertNil(noLink, "a Private List has no Share Link")

        try await repository.saveListDetails(ListDetails(name: "Coffee", visibility: .public), for: listID)
        let original = try await shareLinkToken(for: listID)
        XCTAssertNotNil(original, "going Public creates a Share Link")

        try await repository.saveListDetails(ListDetails(name: "Coffee, renamed", visibility: .public), for: listID)
        let afterRename = try await shareLinkToken(for: listID)
        XCTAssertEqual(afterRename, original, "a save that leaves Visibility alone keeps the token")

        try await repository.regenerateShareLink(for: listID)
        let regenerated = try await shareLinkToken(for: listID)
        XCTAssertNotNil(regenerated)
        XCTAssertNotEqual(regenerated, original, "regenerating replaces the token")

        try await repository.saveListDetails(ListDetails(name: "Coffee", visibility: .private), for: listID)
        let afterPrivate = try await shareLinkToken(for: listID)
        XCTAssertNil(afterPrivate, "going Private removes the Share Link")
    }

    func testAnotherAccountCannotRegenerateTheOwnersShareLink() async throws {
        let listID = try await ownerRepository.create(
            list: ListDetails(name: "Coffee", visibility: .public),
            schema: SchemaDraft()
        )
        createdListIDs.append(listID.rawValue)
        let original = try await shareLinkToken(for: listID)
        let intruder = SupabaseSchemaRepository(
            accountSession: IntegrationTestSupport.accountSession(for: IntegrationTestSupport.otherAccountID)
        )

        await assertThrowsListNotFound { try await intruder.regenerateShareLink(for: listID) }

        let untouched = try await shareLinkToken(for: listID)
        XCTAssertEqual(untouched, original)
    }

    func testDeletingAListRemovesItAndItsShareLink() async throws {
        let repository = ownerRepository
        let listID = try await repository.create(list: ListDetails(name: "Coffee", visibility: .public), schema: SchemaDraft())
        createdListIDs.append(listID.rawValue)

        try await repository.delete(listID: listID)

        let ownedLists = try await repository.loadOwnedLists()
        XCTAssertFalse(ownedLists.contains { $0.id == listID })
        let shareLink = try await shareLinkToken(for: listID)
        XCTAssertNil(shareLink, "its Share Link goes with it")
        await assertThrowsListNotFound { _ = try await repository.loadListDetails(listID: listID) }
    }

    func testAnotherAccountCannotDeleteTheOwnersList() async throws {
        let listID = try await ownerRepository.create(list: ListDetails(name: "Coffee"), schema: SchemaDraft())
        createdListIDs.append(listID.rawValue)
        let intruder = SupabaseSchemaRepository(
            accountSession: IntegrationTestSupport.accountSession(for: IntegrationTestSupport.otherAccountID)
        )

        await assertThrowsListNotFound { try await intruder.delete(listID: listID) }

        let details = try await ownerRepository.loadListDetails(listID: listID)
        XCTAssertEqual(details.name, "Coffee", "the List is still there")
    }

    func testOwnedListsAreEveryListTheAccountOwnsNewestFirstWithTheirDetails() async throws {
        let repository = ownerRepository
        let olderDetails = ListDetails(
            name: "Coffee",
            description: "Where to sit and work",
            visibility: .public,
            icon: .symbol(name: "cup.and.saucer"),
            fontColor: .orange
        )
        let olderID = try await repository.create(list: olderDetails, schema: Self.newListSchema)
        createdListIDs.append(olderID.rawValue)
        let newerID = try await repository.create(list: ListDetails(name: "Bakeries"), schema: SchemaDraft())
        createdListIDs.append(newerID.rawValue)

        let ownedLists = try await repository.loadOwnedLists()

        let createdOnes = ownedLists.filter { [olderID, newerID].contains($0.id) }
        XCTAssertEqual(createdOnes, [
            ListSummary(id: newerID, details: ListDetails(name: "Bakeries")),
            ListSummary(id: olderID, details: olderDetails),
        ])
        XCTAssertTrue(ownedLists.contains { $0.id == SeededEntryFixtures.listID })
    }

    func testOwnedListsLeaveOutAnotherAccountsLists() async throws {
        let ownersListID = try await ownerRepository.create(list: ListDetails(name: "Coffee"), schema: SchemaDraft())
        createdListIDs.append(ownersListID.rawValue)
        let otherRepository = SupabaseSchemaRepository(
            accountSession: IntegrationTestSupport.accountSession(for: IntegrationTestSupport.otherAccountID)
        )

        let otherAccountsLists = try await otherRepository.loadOwnedLists()

        XCTAssertFalse(otherAccountsLists.contains { $0.id == ownersListID })
        XCTAssertFalse(otherAccountsLists.contains { $0.id == SeededEntryFixtures.listID })
    }

    func testLoadingAListThatDoesNotExistIsListNotFound() async throws {
        let repository = ownerRepository

        await assertThrowsListNotFound { _ = try await repository.load(listID: ListID()) }
        await assertThrowsListNotFound { _ = try await repository.loadListDetails(listID: ListID()) }
    }

    private func shareLinkToken(for listID: ListID) async throws -> String? {
        let rows: [ShareLinkTokenRow] = try await IntegrationTestSupport.serviceRoleClient
            .from("share_link").select("token").eq("list_id", value: listID.rawValue).execute().value
        return rows.first?.token
    }

    private func assertThrowsListNotFound(
        file: StaticString = #filePath,
        line: UInt = #line,
        _ operation: () async throws -> Void
    ) async {
        do {
            try await operation()
            XCTFail("expected .listNotFound", file: file, line: line)
        } catch let error as SchemaRepositoryError {
            XCTAssertEqual(error, .listNotFound, file: file, line: line)
        } catch {
            XCTFail("expected .listNotFound, got \(error)", file: file, line: line)
        }
    }

    /// Three Fields covering an Option-bearing Type, a plain one, and a bounded Number. Computed
    /// rather than a stored `static let`, so every test gets its own Field and Option ids: a Field
    /// id is a primary key across the whole table, so two Lists sharing one is not a thing the
    /// backend can (or should) accept.
    private static var newListSchema: SchemaDraft {
        SchemaDraft(
            fields: [
                FieldDraft(
                    name: "Roast",
                    type: .singleSelect,
                    options: [FieldOptionDraft(name: "Light"), FieldOptionDraft(name: "Dark")],
                    position: 0
                ),
                FieldDraft(name: "Wifi", type: .boolean, position: 1),
                FieldDraft(name: "Price", type: .number, lowerBound: 1, upperBound: 4, position: 2),
            ],
            ratingEnabled: true,
            ratingRequired: false
        )
    }
}

private struct FieldValueCountRow: Decodable {
    let id: UUID
}

private struct ShareLinkTokenRow: Decodable {
    let token: String
}
