import Foundation

/// Fixture `SchemaDraft`s standing in for what a real `SchemaRepository.load` would compute from
/// a List's Entries — used by tests and, until a real List browser exists, by `CuratrApp` to
/// drive the edit flow in the Simulator.
enum SchemaFixtures {
    /// A Schema belonging to a List that already has Entries: an Author Field locked by values
    /// already recorded against it, a Genre Field also locked but offering the "-> Multi" widen
    /// shortcut, and a Notes Field nothing has written a value into yet — so it stays freely
    /// editable even though the rest of the Schema isn't new.
    static var editingExistingSchema: SchemaDraft {
        var draft = SchemaDraft(ratingEnabled: true, ratingRequired: false)

        let authorID = draft.addField(type: .text)
        var author = draft.fields.first { $0.id == authorID }!
        author.name = "Author"
        author.isRequired = true
        draft.updateField(author)
        author.hasValues = true
        draft.updateField(author)

        let genreID = draft.addField(type: .singleSelect)
        var genre = draft.fields.first { $0.id == genreID }!
        genre.name = "Genre"
        genre.options = [
            FieldOptionDraft(name: "Fiction", inUse: true),
            FieldOptionDraft(name: "Non-Fiction", inUse: false)
        ]
        draft.updateField(genre)
        genre.hasValues = true
        draft.updateField(genre)

        let notesID = draft.addField(type: .text)
        var notes = draft.fields.first { $0.id == notesID }!
        notes.name = "Notes"
        draft.updateField(notes)

        return draft
    }
}
