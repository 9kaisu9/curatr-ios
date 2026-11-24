import Foundation

/// An Entry as it is stored: what the Entry list and the Entry screen show. Unlike `EntryDraft`,
/// its values are keyed by Field rather than laid out in Schema order, because a stored Entry is
/// not shaped by today's Schema — it may hold a value the Schema would now reject, or lack one the
/// Schema now requires (ADR-0002). Only editing it lays it back out against a Schema, via
/// `EntryDraft(entry:schema:)`.
struct Entry: Identifiable, Hashable, Sendable {
    let id: EntryID
    var name: String
    var rating: Double?
    var mainPhoto: PhotoID?
    var place: Place?
    /// Whether the List marks this Entry as one that matters (#192). The Entry's own, not a
    /// viewer's: everyone who can see the List sees the same Favorites, and every List has them.
    var isFavorite: Bool
    /// Hidden from everyone but its List's owner after an intimate image Report (CONTEXT.md, Report):
    /// only the owner ever sees an Entry with this set.
    var isHeld = false
    /// When the Entry was added, as the server recorded it: what Spreadsheet Export's "Date added"
    /// column reads. `nil` from a backend predating it.
    var addedAt: Date?
    /// Every value the Entry holds for a live Field, a Photo Field's Photos included.
    var fieldValues: [FieldDraft.ID: FieldValue]

    init(
        id: EntryID,
        name: String,
        rating: Double?,
        mainPhoto: PhotoID? = nil,
        place: Place? = nil,
        isFavorite: Bool = false,
        addedAt: Date? = nil,
        fieldValues: [FieldDraft.ID: FieldValue]
    ) {
        self.id = id
        self.name = name
        self.rating = rating
        self.mainPhoto = mainPhoto
        self.place = place
        self.isFavorite = isFavorite
        self.addedAt = addedAt
        self.fieldValues = fieldValues
    }

    /// The Entry's Place as `schema` shows it: none while the List has Places off, though the Entry
    /// keeps the one it holds (ADR-0002).
    func place(in schema: SchemaDraft) -> Place? {
        schema.placesEnabled ? place : nil
    }

    /// Every Photo this Entry holds: its Main Photo first, then each Photo Field's. Unordered
    /// across Fields, since a stored Entry isn't laid out in Schema order.
    var photoIDs: [PhotoID] {
        [mainPhoto].compactMap { $0 } + fieldValues.values.flatMap { $0.photoIDs ?? [] }
    }

    /// The Entry a brand-new draft becomes once saved: its trimmed Name, as `save_entry` stores it,
    /// and only the values it actually holds.
    init(draft: EntryDraft) {
        self.init(id: EntryID(rawValue: draft.id), name: draft.trimmedName, rating: nil, fieldValues: [:])
        self = updated(with: draft)
    }

    /// This Entry once `draft` — an edit of it — has been saved. Name, Main Photo, Rating and the
    /// Favorite mark are replaced, as is the value of every Field the draft carries, cleared ones
    /// included, and the Place if the draft covers it. A value for any Field the draft doesn't carry
    /// is kept: the draft was laid out against one Schema, and a value outside it isn't something
    /// the edit could have meant to remove.
    func updated(with draft: EntryDraft) -> Entry {
        var updated = self
        updated.name = draft.trimmedName
        updated.rating = draft.rating
        updated.mainPhoto = draft.mainPhoto
        updated.isFavorite = draft.isFavorite
        if draft.coversPlace {
            updated.place = draft.place
        }
        for fieldValue in draft.fieldValues {
            updated.fieldValues[fieldValue.fieldID] = fieldValue.value
        }
        return updated
    }
}

extension EntryDraft {
    /// A draft for editing a stored Entry, laid out against today's `schema`: one value per Field in
    /// Schema order, each holding whatever the Entry already stores there. Nothing is corrected on
    /// the way in — a Number outside the Field's current bounds stays exactly as stored, and a
    /// Required Field added since the Entry was recorded starts empty, so `validate(against:)`
    /// blocks the save until it is filled (#13, ADR-0002).
    init(entry: Entry, schema: SchemaDraft) {
        self.init(
            id: entry.id.rawValue,
            name: entry.name,
            mainPhoto: entry.mainPhoto,
            rating: entry.rating,
            fieldValues: schema.fields.map { FieldValueDraft(fieldID: $0.id, value: entry.fieldValues[$0.id]) },
            place: entry.place,
            coversPlace: schema.placesEnabled,
            isFavorite: entry.isFavorite
        )
    }
}
