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
    /// Whether Voice Entry proposed the current `rating` and the user hasn't edited it since.
    private(set) var ratingWasProposedByVoice: Bool
    /// One value per Field the Entry's List's Schema defines, in Schema order.
    private(set) var fieldValues: [FieldValueDraft]
    private(set) var place: Place?
    /// Whether Voice Entry proposed the current `place` — the top match for the place it heard —
    /// and the user hasn't changed or cleared it since.
    private(set) var placeWasProposedByVoice: Bool
    /// Whether this draft speaks for the Entry's Place — true when it was laid out against a Schema
    /// with Places on. One that doesn't never showed the Place, so saving it leaves the Place as
    /// stored, the way a value for a Field the draft doesn't carry is left.
    private(set) var coversPlace: Bool
    /// Whether the Entry is a Favorite (#192). Every List has the mark, so unlike a Place there's
    /// nothing for a draft not to cover.
    private(set) var isFavorite: Bool
    /// Whether Voice Entry proposed the mark — the speaker called the Entry a favourite — and the
    /// user hasn't changed it since.
    private(set) var favoriteWasProposedByVoice: Bool

    init(
        id: UUID = UUID(),
        name: String = "",
        nameWasProposedByVoice: Bool = false,
        mainPhoto: PhotoID? = nil,
        rating: Double? = nil,
        ratingWasProposedByVoice: Bool = false,
        fieldValues: [FieldValueDraft] = [],
        place: Place? = nil,
        placeWasProposedByVoice: Bool = false,
        coversPlace: Bool = false,
        isFavorite: Bool = false,
        favoriteWasProposedByVoice: Bool = false
    ) {
        self.id = id
        self.name = name
        self.nameWasProposedByVoice = nameWasProposedByVoice
        self.mainPhoto = mainPhoto
        self.rating = rating
        self.ratingWasProposedByVoice = ratingWasProposedByVoice
        self.fieldValues = fieldValues
        self.place = place
        self.placeWasProposedByVoice = placeWasProposedByVoice
        self.coversPlace = coversPlace
        self.isFavorite = isFavorite
        self.favoriteWasProposedByVoice = favoriteWasProposedByVoice
    }

    /// A blank Entry ready for the typed path: one unset `FieldValueDraft` per Field in `schema`,
    /// in Schema order, so the form has somewhere to bind for every Field regardless of Type.
    init(schema: SchemaDraft) {
        self.init(fieldValues: schema.fields.map { FieldValueDraft(fieldID: $0.id) }, coversPlace: schema.placesEnabled)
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

    /// Sets the Entry's Rating as the user's own, clearing `ratingWasProposedByVoice`.
    mutating func setRating(_ newValue: Double?) {
        rating = newValue
        ratingWasProposedByVoice = false
    }

    /// Sets the Entry's Rating as Voice Entry extraction proposed it, flagged until the user edits
    /// it via `setRating(_:)`.
    mutating func setProposedRating(_ newValue: Double) {
        rating = newValue
        ratingWasProposedByVoice = true
    }

    mutating func setMainPhoto(_ newValue: PhotoID?) {
        mainPhoto = newValue
    }

    /// Sets the Entry's Place as the user's own, or clears it with `nil`, clearing
    /// `placeWasProposedByVoice`. A new pick replaces the whole snapshot.
    mutating func setPlace(_ newValue: Place?) {
        place = newValue
        placeWasProposedByVoice = false
    }

    /// Sets the Entry's Place as Voice Entry proposed it, flagged until the user changes it via
    /// `setPlace(_:)`.
    mutating func setProposedPlace(_ newValue: Place) {
        place = newValue
        placeWasProposedByVoice = true
    }

    /// Marks or unmarks the Entry as a Favorite as the user's own choice, clearing
    /// `favoriteWasProposedByVoice`.
    mutating func setFavorite(_ newValue: Bool) {
        isFavorite = newValue
        favoriteWasProposedByVoice = false
    }

    /// Sets the mark as Voice Entry proposed it, flagged until the user changes it via
    /// `setFavorite(_:)`.
    mutating func setProposedFavorite(_ newValue: Bool) {
        isFavorite = newValue
        favoriteWasProposedByVoice = true
    }

    /// Every Photo this draft holds: its Main Photo first, then each Photo Field's in Schema order.
    var photoIDs: [PhotoID] {
        [mainPhoto].compactMap { $0 } + fieldValues.flatMap { $0.value?.photoIDs ?? [] }
    }

    /// This draft — the form as it stands — with a Voice Entry proposal laid over it. A proposal
    /// only adds or corrects: whatever it left blank keeps the value already here (so a second
    /// recording fills what the first missed, and Photos, which extraction never proposes, stay
    /// put), and a value it repeats unchanged keeps its typed-or-voiced origin.
    func merging(voiceProposal proposal: EntryDraft) -> EntryDraft {
        var merged = self
        if !proposal.trimmedName.isEmpty, proposal.name != name {
            merged.setProposedName(proposal.name)
        }
        if let rating = proposal.rating, rating != self.rating {
            merged.setProposedRating(rating)
        }
        if let place = proposal.place, place != self.place {
            merged.setProposedPlace(place)
        }
        // Extraction only ever proposes the mark, never its absence: not hearing "favourite" says
        // nothing about an Entry already marked.
        if proposal.isFavorite, !isFavorite {
            merged.setProposedFavorite(true)
        }
        for proposed in proposal.fieldValues {
            guard let value = proposed.value, value != fieldValue(for: proposed.fieldID)?.value else { continue }
            merged.setProposedFieldValue(value, for: proposed.fieldID)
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
    /// Name, a missing Rating or Place when the Schema requires one, or a Required Field with no value —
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
        if schema.placesRequired, place == nil {
            issues.append(.missingPlace)
        }
        for field in schema.fields where field.isRequired {
            if fieldValue(for: field.id)?.value == nil {
                issues.append(.missingRequiredField(fieldID: field.id))
            }
        }
        return issues
    }
}
