import Foundation

/// An in-memory, in-progress Entry: no SwiftUI, no networking, no persistence. The one seam the
/// typed and Voice Entry paths both converge on — extraction produces one, typing builds one
/// directly, and the same Add Entry form renders either. Its `id` is minted on-device at creation
/// (the map's standing client-generated-ids mitigation), so a save request is always safe to
/// repeat if a reply is lost.
///
/// Photos are held by id only — `mainPhoto` and each Photo Field's `FieldValue.photo`. Their bytes
/// wait on-device in `PhotoUploads` until the Entry is saved, and are uploaded after it.
struct EntryDraft: Identifiable, Equatable, Sendable {
    let id: UUID
    private(set) var name: String
    /// Whether Voice Entry proposed the current `name` and the user hasn't edited it since —
    /// flagged specifically because #17's bake-off found Name the field most likely to need a fix.
    private(set) var nameWasProposedByVoice: Bool
    private(set) var mainPhoto: PhotoID?
    private(set) var rating: Double?
    /// One value per Field the Entry's List's Schema defines, in Schema order.
    private(set) var fieldValues: [FieldValueDraft]

    init(
        id: UUID = UUID(),
        name: String = "",
        nameWasProposedByVoice: Bool = false,
        mainPhoto: PhotoID? = nil,
        rating: Double? = nil,
        fieldValues: [FieldValueDraft] = []
    ) {
        self.id = id
        self.name = name
        self.nameWasProposedByVoice = nameWasProposedByVoice
        self.mainPhoto = mainPhoto
        self.rating = rating
        self.fieldValues = fieldValues
    }

    /// A blank Entry ready for the typed path: one unset `FieldValueDraft` per Field in `schema`,
    /// in Schema order, so the form has somewhere to bind for every Field regardless of Type.
    init(schema: SchemaDraft) {
        self.init(fieldValues: schema.fields.map { FieldValueDraft(fieldID: $0.id) })
    }

    var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Sets the Entry's Name as the user's own — typing it, or editing a voice proposal — which
    /// always clears `nameWasProposedByVoice`.
    mutating func setName(_ newValue: String) {
        name = newValue
        nameWasProposedByVoice = false
    }

    /// Sets the Entry's Name as Voice Entry extraction proposed it, flagged until the user edits
    /// it via `setName(_:)`.
    mutating func setProposedName(_ newValue: String) {
        name = newValue
        nameWasProposedByVoice = true
    }

    mutating func setRating(_ newValue: Double?) {
        rating = newValue
    }

    mutating func setMainPhoto(_ newValue: PhotoID?) {
        mainPhoto = newValue
    }

    /// Every Photo this draft holds: its Main Photo first, then each Photo Field's in Schema order.
    var photoIDs: [PhotoID] {
        [mainPhoto].compactMap { $0 } + fieldValues.flatMap { $0.value?.photoIDs ?? [] }
    }

    /// This draft — a Voice Entry proposal — with the Photos already attached to `current` carried
    /// over. Extraction never proposes a Photo, so a proposal replacing the form wholesale would
    /// otherwise drop every one the user took before recording.
    func keepingPhotos(from current: EntryDraft) -> EntryDraft {
        var merged = self
        merged.mainPhoto = current.mainPhoto
        for fieldValue in current.fieldValues {
            if let photos = fieldValue.value?.photoIDs {
                merged.setFieldValue(.photo(photos), for: fieldValue.fieldID)
            }
        }
        return merged
    }

    /// The value currently held for `fieldID`, or `nil` if this Entry carries no `FieldValueDraft`
    /// for it at all (never true for a draft built via `init(schema:)`).
    func fieldValue(for fieldID: FieldDraft.ID) -> FieldValueDraft? {
        fieldValues.first { $0.fieldID == fieldID }
    }

    /// Sets the value for `fieldID` as the user's own, clearing `wasProposedByVoice` on that value
    /// only. No-op if this Entry carries no `FieldValueDraft` for `fieldID`.
    mutating func setFieldValue(_ newValue: FieldValue?, for fieldID: FieldDraft.ID) {
        guard let index = fieldValues.firstIndex(where: { $0.fieldID == fieldID }) else { return }
        fieldValues[index].setValue(newValue)
    }

    /// Sets the value for `fieldID` as Voice Entry extraction proposed it. No-op if this Entry
    /// carries no `FieldValueDraft` for `fieldID`.
    mutating func setProposedFieldValue(_ newValue: FieldValue?, for fieldID: FieldDraft.ID) {
        guard let index = fieldValues.firstIndex(where: { $0.fieldID == fieldID }) else { return }
        fieldValues[index].setProposedValue(newValue)
    }

    /// Blocking issues that gate whether this draft is savable, checked against `schema`: a blank
    /// Name, a missing Rating when the Schema requires one, or a Required Field with no value —
    /// the same two rules (Name, Required) that gate a save everywhere else in the domain, never
    /// anything about how a value arrived. An Entry built by hand and one built from a scripted
    /// extractor's output validate identically; there is no separate "voice" validation path.
    func validate(against schema: SchemaDraft) -> [EntryDraftIssue] {
        var issues: [EntryDraftIssue] = []
        if trimmedName.isEmpty {
            issues.append(.blankName)
        }
        if schema.ratingEnabled, schema.ratingRequired, rating == nil {
            issues.append(.missingRating)
        }
        for field in schema.fields where field.isRequired {
            if fieldValue(for: field.id)?.value == nil {
                issues.append(.missingRequiredField(fieldID: field.id))
            }
        }
        return issues
    }
}
