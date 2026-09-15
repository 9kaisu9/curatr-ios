import XCTest
@testable import Curatr

final class FakeSchemaRepositoryTests: XCTestCase {
    func testCreateRecordsTheListAndSchemaAndReturnsAnID() async throws {
        let repository = FakeSchemaRepository()
        var draft = SchemaDraft()
        draft.addField(type: .text)
        let list = NewList(name: "Restaurants")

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
        let list = NewList(name: "Restaurants", description: "Places I've eaten")

        _ = try await repository.create(list: list, schema: draft)

        let createdLists = await repository.createdLists
        XCTAssertEqual(createdLists[0].list.description, "Places I've eaten")
    }

    func testCreateDefaultsToPrivateVisibility() async throws {
        let repository = FakeSchemaRepository()
        let draft = SchemaDraft()
        let list = NewList(name: "Restaurants")

        _ = try await repository.create(list: list, schema: draft)

        let createdLists = await repository.createdLists
        XCTAssertEqual(createdLists[0].list.visibility, .private)
    }

    func testCreatePassesTheListVisibilityThrough() async throws {
        let repository = FakeSchemaRepository()
        let draft = SchemaDraft()
        let list = NewList(name: "Restaurants", visibility: .public)

        _ = try await repository.create(list: list, schema: draft)

        let createdLists = await repository.createdLists
        XCTAssertEqual(createdLists[0].list.visibility, .public)
    }

    func testCreatePassesTheListIconThrough() async throws {
        let repository = FakeSchemaRepository()
        let draft = SchemaDraft()
        let list = NewList(name: "Restaurants", icon: .symbol(name: "fork.knife", iconColor: .orange, backgroundColor: .teal))

        _ = try await repository.create(list: list, schema: draft)

        let createdLists = await repository.createdLists
        XCTAssertEqual(createdLists[0].list.icon, .symbol(name: "fork.knife", iconColor: .orange, backgroundColor: .teal))
    }

    func testCreatePassesAPhotoListIconThrough() async throws {
        let repository = FakeSchemaRepository()
        let draft = SchemaDraft()
        let photoData = Data([0x01, 0x02, 0x03])
        let list = NewList(name: "Restaurants", icon: .photo(photoData))

        _ = try await repository.create(list: list, schema: draft)

        let createdLists = await repository.createdLists
        XCTAssertEqual(createdLists[0].list.icon, .photo(photoData))
    }

    func testCreateDefaultsToNoIcon() async throws {
        let repository = FakeSchemaRepository()
        let draft = SchemaDraft()
        let list = NewList(name: "Restaurants")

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
        let fixture = SchemaFixtures.editingExistingSchema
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
}
