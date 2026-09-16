import Foundation

/// Fixtures standing in for a real List browser's "Add Entry" entry point — used by
/// `CuratrApp` to drive the Add Entry screen in the Simulator ahead of any real navigation home,
/// the same precedent `EditListFixtures` set for the Schema builder. Exercises every Field Type,
/// including a Select Field with a retired Option and a Number Field with bounds set.
enum AddEntryFixtures {
    static let listID = ListID()

    static var schema: SchemaDraft {
        var draft = SchemaDraft(ratingEnabled: true, ratingRequired: true)

        let cuisineID = draft.addField(type: .singleSelect)
        var cuisine = draft.fields.first { $0.id == cuisineID }!
        cuisine.name = "Cuisine"
        cuisine.options = [
            FieldOptionDraft(name: "Italian", inUse: true),
            FieldOptionDraft(name: "Thai", inUse: true),
            FieldOptionDraft(name: "Discontinued", retired: true, inUse: true),
        ]
        draft.updateField(cuisine)

        let priceLevelID = draft.addField(type: .number)
        var priceLevel = draft.fields.first { $0.id == priceLevelID }!
        priceLevel.name = "Price Level"
        priceLevel.lowerBound = 1
        priceLevel.upperBound = 4
        draft.updateField(priceLevel)

        let visitedID = draft.addField(type: .date)
        var visited = draft.fields.first { $0.id == visitedID }!
        visited.name = "Visited On"
        draft.updateField(visited)

        let wouldReturnID = draft.addField(type: .boolean)
        var wouldReturn = draft.fields.first { $0.id == wouldReturnID }!
        wouldReturn.name = "Would Return"
        draft.updateField(wouldReturn)

        let dietaryTagsID = draft.addField(type: .multiSelect)
        var dietaryTags = draft.fields.first { $0.id == dietaryTagsID }!
        dietaryTags.name = "Dietary Tags"
        dietaryTags.isRequired = true
        dietaryTags.options = [
            FieldOptionDraft(name: "Vegetarian", inUse: true),
            FieldOptionDraft(name: "Vegan", inUse: false),
            FieldOptionDraft(name: "Gluten-Free", inUse: false),
        ]
        draft.updateField(dietaryTags)

        let notesID = draft.addField(type: .text)
        var notes = draft.fields.first { $0.id == notesID }!
        notes.name = "Notes"
        draft.updateField(notes)

        let menuPhotosID = draft.addField(type: .photo)
        var menuPhotos = draft.fields.first { $0.id == menuPhotosID }!
        menuPhotos.name = "Menu Photos"
        draft.updateField(menuPhotos)

        return draft
    }
}
