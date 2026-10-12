import XCTest
@testable import Curatr

final class FakeSchemaRepositoryTests: XCTestCase {
    func testCreateRecordsTheListAndSchemaAndReturnsAnID() async throws {
        let repository = FakeSchemaRepository()
        var draft = SchemaDraft()
        draft.addField(type: .text)
        let list = ListDetails(name: "Restaurants")

        let listID = try await repository.create(list: list, schema: draft)

        let createdLists = await repository.createdLists
        XCTAssertEqual(createdLists.count, 1)
        XCTAssertEqual(createdLists[0].list, list)
        XCTAssertEqual(createdLists[0].schema, draft)
        XCTAssertNotNil(listID)
    }

    func testCreatePassesTheListDescriptionThrough() async throws {
        let repository = FakeSchemaRepository()
        let draft = SchemaDraft()
        let list = ListDetails(name: "Restaurants", description: "Places I've eaten")

        _ = try await repository.create(list: list, schema: draft)

        let createdLists = await repository.createdLists
        XCTAssertEqual(createdLists[0].list.description, "Places I've eaten")
    }

    func testCreateDefaultsToPrivateVisibility() async throws {
        let repository = FakeSchemaRepository()
        let draft = SchemaDraft()
        let list = ListDetails(name: "Restaurants")

        _ = try await repository.create(list: list, schema: draft)

        let createdLists = await repository.createdLists
        XCTAssertEqual(createdLists[0].list.visibility, .private)
    }

    func testCreatePassesTheListVisibilityThrough() async throws {
        let repository = FakeSchemaRepository()
        let draft = SchemaDraft()
        let list = ListDetails(name: "Restaurants", visibility: .public)

        _ = try await repository.create(list: list, schema: draft)

        let createdLists = await repository.createdLists
        XCTAssertEqual(createdLists[0].list.visibility, .public)
    }

    func testCreatePassesTheListIconThrough() async throws {
        let repository = FakeSchemaRepository()
        let draft = SchemaDraft()
        let list = ListDetails(name: "Restaurants", icon: .symbol(name: "fork.knife", iconColor: .orange, backgroundColor: .teal))

        _ = try await repository.create(list: list, schema: draft)

        let createdLists = await repository.createdLists
        XCTAssertEqual(createdLists[0].list.icon, .symbol(name: "fork.knife", iconColor: .orange, backgroundColor: .teal))
    }

    func testCreatePassesAPhotoListIconThrough() async throws {
        let repository = FakeSchemaRepository()
        let draft = SchemaDraft()
        let photoID = PhotoID()
        let list = ListDetails(name: "Restaurants", icon: .photo(photoID))

        _ = try await repository.create(list: list, schema: draft)

        let createdLists = await repository.createdLists
        XCTAssertEqual(createdLists[0].list.icon, .photo(photoID))
    }

    func testCreateDefaultsToNoIcon() async throws {
        let repository = FakeSchemaRepository()
        let draft = SchemaDraft()
        let list = ListDetails(name: "Restaurants")

        _ = try await repository.create(list: list, schema: draft)

        let createdLists = await repository.createdLists
        XCTAssertNil(createdLists[0].list.icon)
    }

    func testSaveRecordsTheSchemaAndListID() async throws {
        let repository = FakeSchemaRepository()
        let listID = ListID()
        var draft = SchemaDraft()
        draft.addField(type: .text)

        try await repository.save(schema: draft, for: listID)

        let savedSchemas = await repository.savedSchemas
        XCTAssertEqual(savedSchemas.count, 1)
        XCTAssertEqual(savedSchemas[0].schema, draft)
        XCTAssertEqual(savedSchemas[0].listID, listID)
    }

    func testLoadReturnsTheSeededFixtureSchema() async throws {
        let listID = ListID()
        let fixture = EditListFixtures.editingExistingSchema
        let repository = FakeSchemaRepository(schemasByListID: [listID: fixture])

        let loaded = try await repository.load(listID: listID)

        XCTAssertEqual(loaded, fixture)
        XCTAssertTrue(loaded.fields.contains { $0.hasValues })
    }

    func testLoadThrowsForAnUnknownListID() async throws {
        let repository = FakeSchemaRepository()

        do {
            _ = try await repository.load(listID: ListID())
            XCTFail("Expected load to throw for an unseeded List id")
        } catch SchemaRepositoryError.listNotFound {
            // expected
        }
    }

    func testLoadListDetailsReturnsTheSeededFixture() async throws {
        let listID = ListID()
        let fixture = EditListFixtures.editingExistingListDetails
        let repository = FakeSchemaRepository(listDetailsByListID: [listID: fixture])

        let loaded = try await repository.loadListDetails(listID: listID)

        XCTAssertEqual(loaded, fixture)
    }

    func testLoadListDetailsThrowsForAnUnknownListID() async throws {
        let repository = FakeSchemaRepository()

        do {
            _ = try await repository.loadListDetails(listID: ListID())
            XCTFail("Expected loadListDetails to throw for an unseeded List id")
        } catch SchemaRepositoryError.listNotFound {
            // expected
        }
    }

    func testSaveListDetailsRecordsTheDetailsAndListID() async throws {
        let repository = FakeSchemaRepository()
        let listID = ListID()
        let details = ListDetails(name: "Restaurants", description: "Places I've eaten", visibility: .public)

        try await repository.saveListDetails(details, for: listID)

        let saved = await repository.savedListDetails
        XCTAssertEqual(saved.count, 1)
        XCTAssertEqual(saved[0].details, details)
        XCTAssertEqual(saved[0].listID, listID)
    }

    func testSaveListDetailsFailingDoesNotPreventSaveFromSucceeding() async throws {
        struct StubError: Error {}
        let repository = FakeSchemaRepository(saveListDetailsError: StubError())
        let listID = ListID()
        var draft = SchemaDraft()
        draft.addField(type: .text)

        do {
            try await repository.saveListDetails(ListDetails(name: "Restaurants"), for: listID)
            XCTFail("Expected saveListDetails to throw")
        } catch is StubError {
            // expected
        }
        try await repository.save(schema: draft, for: listID)

        let savedListDetails = await repository.savedListDetails
        let savedSchemas = await repository.savedSchemas
        XCTAssertTrue(savedListDetails.isEmpty)
        XCTAssertEqual(savedSchemas.count, 1)
    }

    func testSaveFailingDoesNotPreventSaveListDetailsFromSucceeding() async throws {
        struct StubError: Error {}
        let repository = FakeSchemaRepository(saveError: StubError())
        let listID = ListID()
        let details = ListDetails(name: "Restaurants")

        do {
            try await repository.save(schema: SchemaDraft(), for: listID)
            XCTFail("Expected save to throw")
        } catch is StubError {
            // expected
        }
        try await repository.saveListDetails(details, for: listID)

        let savedSchemas = await repository.savedSchemas
        let savedListDetails = await repository.savedListDetails
        XCTAssertTrue(savedSchemas.isEmpty)
        XCTAssertEqual(savedListDetails.count, 1)
    }

    func testLoadListDetailsAndLoadAreSeededIndependently() async throws {
        let listID = ListID()
        let schemaFixture = EditListFixtures.editingExistingSchema
        let detailsFixture = EditListFixtures.editingExistingListDetails
        let repository = FakeSchemaRepository(
            schemasByListID: [listID: schemaFixture],
            listDetailsByListID: [listID: detailsFixture]
        )

        let schema = try await repository.load(listID: listID)
        let details = try await repository.loadListDetails(listID: listID)

        XCTAssertEqual(schema, schemaFixture)
        XCTAssertEqual(details, detailsFixture)
    }

    func testACreatedListAppearsAmongTheOwnedLists() async throws {
        let repository = FakeSchemaRepository()
        let details = ListDetails(name: "Restaurants", description: "Places I've eaten")

        let listID = try await repository.create(list: details, schema: SchemaDraft())

        let ownedLists = try await repository.loadOwnedLists()
        XCTAssertEqual(ownedLists, [ListSummary(id: listID, details: details)])
    }

    func testOwnedListsAreNewestFirst() async throws {
        let repository = FakeSchemaRepository()

        let olderID = try await repository.create(list: ListDetails(name: "Restaurants"), schema: SchemaDraft())
        let newerID = try await repository.create(list: ListDetails(name: "Coffee"), schema: SchemaDraft())

        let ownedLists = try await repository.loadOwnedLists()
        XCTAssertEqual(ownedLists.map(\.id), [newerID, olderID])
    }

    func testAnEditedListShowsItsNewDetailsAmongTheOwnedLists() async throws {
        let repository = FakeSchemaRepository()
        let listID = try await repository.create(list: ListDetails(name: "Restaurants"), schema: SchemaDraft())
        let renamed = ListDetails(name: "Steakhouses", visibility: .public)

        try await repository.saveListDetails(renamed, for: listID)

        let ownedLists = try await repository.loadOwnedLists()
        XCTAssertEqual(ownedLists, [ListSummary(id: listID, details: renamed)])
    }

    func testASavedSchemaIsWhatTheNextLoadReturns() async throws {
        let repository = FakeSchemaRepository()
        let listID = try await repository.create(list: ListDetails(name: "Restaurants"), schema: SchemaDraft())
        var edited = SchemaDraft()
        edited.addField(type: .text)

        try await repository.save(schema: edited, for: listID)

        let loaded = try await repository.load(listID: listID)
        XCTAssertEqual(loaded, edited)
    }

    func testRegeneratingAPublicListsShareLinkIsRecorded() async throws {
        let repository = FakeSchemaRepository()
        let listID = try await repository.create(list: ListDetails(name: "Restaurants", visibility: .public), schema: SchemaDraft())

        try await repository.regenerateShareLink(for: listID)

        let regenerated = await repository.regeneratedShareLinks
        XCTAssertEqual(regenerated, [listID])
    }

    func testRegeneratingAnUnknownListsShareLinkIsListNotFound() async throws {
        let repository = FakeSchemaRepository()

        do {
            try await repository.regenerateShareLink(for: ListID())
            XCTFail("Expected regenerateShareLink to throw for an unseeded List id")
        } catch SchemaRepositoryError.listNotFound {
            // expected
        }
    }

    func testAPrivateListHasNoShareLinkToRegenerate() async throws {
        let repository = FakeSchemaRepository()
        let listID = try await repository.create(list: ListDetails(name: "Restaurants"), schema: SchemaDraft())

        do {
            try await repository.regenerateShareLink(for: listID)
            XCTFail("Expected regenerateShareLink to throw for a Private List")
        } catch SchemaRepositoryError.saveFailed {
            // expected
        }
        let regenerated = await repository.regeneratedShareLinks
        XCTAssertTrue(regenerated.isEmpty)
    }

    func testADeletedListIsGoneFromOwnedListsAndCanNoLongerBeLoaded() async throws {
        let repository = FakeSchemaRepository()
        let keptID = try await repository.create(list: ListDetails(name: "Coffee"), schema: SchemaDraft())
        let deletedID = try await repository.create(list: ListDetails(name: "Restaurants"), schema: SchemaDraft())

        try await repository.delete(listID: deletedID)

        let ownedLists = try await repository.loadOwnedLists()
        XCTAssertEqual(ownedLists.map(\.id), [keptID])
        let deleted = await repository.deletedListIDs
        XCTAssertEqual(deleted, [deletedID])
        do {
            _ = try await repository.loadListDetails(listID: deletedID)
            XCTFail("Expected a deleted List to be listNotFound")
        } catch SchemaRepositoryError.listNotFound {
            // expected
        }
    }

    func testDeletingAnUnknownListIsListNotFound() async throws {
        let repository = FakeSchemaRepository()

        do {
            try await repository.delete(listID: ListID())
            XCTFail("Expected delete to throw for an unseeded List id")
        } catch SchemaRepositoryError.listNotFound {
            // expected
        }
        let deleted = await repository.deletedListIDs
        XCTAssertTrue(deleted.isEmpty)
    }
}
