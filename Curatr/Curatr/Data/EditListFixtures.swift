import Foundation

/// Fixtures standing in for what a real `SchemaRepository` conformance would compute from a
/// List's own row and its Entries — used by tests and, until a real List browser exists, by
/// `CuratrApp` to drive the edit flow in the Simulator.
enum EditListFixtures {
    /// The identity of the same List `editingExistingSchema` belongs to — kept separate per
    /// ADR-0008, loaded and saved through its own repository calls.
    static var editingExistingListDetails: ListDetails {
        ListDetails(
            name: "Books I've Read",
            description: "Everything since I started keeping track.",
            visibility: .private
        )
    }

    /// A Schema belonging to a List that already has Entries: an Author Field locked by values
    /// already recorded against it, a Genre Field also locked but offering the "→ Pick many" widen
    /// shortcut, and a Notes Field nothing has written a value into yet — so it stays freely
    /// editable even though the rest of the Schema isn't new. Notes also carries a `missingCount`
    /// of 4, matching its `hasValues == false`, so marking it Required in the builder demonstrates
    /// the missing-value note from ticket #46.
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
        notes.missingCount = 4
        draft.updateField(notes)

        return draft
    }

    /// Entries already recorded in `schema` (an `editingExistingSchema`), for the Simulator's Entry
    /// list. Taken as a parameter because that Schema mints fresh ids on every read. The second
    /// predates Author becoming Required, so editing it shows the "fill this in to save" block.
    static func existingEntries(in schema: SchemaDraft) -> [Entry] {
        let author = schema.fields.first { $0.name == "Author" }!
        let genre = schema.fields.first { $0.name == "Genre" }!
        return [
            Entry(
                id: EntryID(),
                name: "The Remains of the Day",
                rating: 9.0,
                fieldValues: [author.id: .text("Kazuo Ishiguro"), genre.id: .singleSelect(genre.options[0].id)]
            ),
            Entry(id: EntryID(), name: "Gödel, Escher, Bach", rating: nil, fieldValues: [:]),
        ]
    }
}
