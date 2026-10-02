import Foundation

/// An Entry as it is stored: what the Entry list and the Entry screen show. Unlike `EntryDraft`,
/// its values are keyed by Field rather than laid out in Schema order, because a stored Entry is
/// not shaped by today's Schema — it may hold a value the Schema would now reject, or lack one the
/// Schema now requires (ADR-0002). Only editing it lays it back out against a Schema, via
/// `EntryDraft(entry:schema:)`.
///
/// No Main Photo yet: Photo is its own unbuilt surface (#86), exactly as on `EntryDraft`.
struct Entry: Identifiable, Hashable, Sendable {
    let id: EntryID
    var name: String
    var rating: Double?
    /// Every value the Entry holds for a live Field. Never contains `.photo`.
    var fieldValues: [FieldDraft.ID: FieldValue]

    init(id: EntryID, name: String, rating: Double?, fieldValues: [FieldDraft.ID: FieldValue]) {
        self.id = id
        self.name = name
        self.rating = rating
        self.fieldValues = fieldValues
    }

    /// The Entry a brand-new draft becomes once saved: its trimmed Name, as `save_entry` stores it,
    /// and only the values it actually holds.
    init(draft: EntryDraft) {
        self.init(id: EntryID(rawValue: draft.id), name: draft.trimmedName, rating: nil, fieldValues: [:])
        self = updated(with: draft)
    }

    /// This Entry once `draft` — an edit of it — has been saved. Name and Rating are replaced, as is
    /// the value of every Field the draft carries, cleared ones included. A value for any Field the
    /// draft doesn't carry is kept: the draft was laid out against one Schema, and a value outside
    /// it isn't something the edit could have meant to remove.
    func updated(with draft: EntryDraft) -> Entry {
        var updated = self
        updated.name = draft.trimmedName
        updated.rating = draft.rating
        for fieldValue in draft.fieldValues {
            if case .photo = fieldValue.value {
                updated.fieldValues[fieldValue.fieldID] = nil
            } else {
                updated.fieldValues[fieldValue.fieldID] = fieldValue.value
            }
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
            rating: entry.rating,
            fieldValues: schema.fields.map { FieldValueDraft(fieldID: $0.id, value: entry.fieldValues[$0.id]) }
        )
    }
}
