import Foundation

/// An in-memory, in-progress Schema: an ordered collection of Fields plus the List's Rating and
/// Place configuration. Pure Swift — no SwiftUI, no networking, no persistence. The one seam both the
/// create-List and edit-List flows route through; every mutation Curatr can make to a Schema is
/// expressed here, so the UI layer stays a thin renderer over it.
struct SchemaDraft: Equatable, Sendable {
    private(set) var fields: [FieldDraft]
    private(set) var ratingEnabled: Bool
    private(set) var ratingRequired: Bool
    /// Whether this List's Entries each hold a Place. Off for a new List: plenty of Lists aren't
    /// about places at all.
    private(set) var placesEnabled: Bool
    /// Whether every Entry must hold a Place. Only ever true while `placesEnabled` is.
    private(set) var placesRequired: Bool

    init(
        fields: [FieldDraft] = [],
        ratingEnabled: Bool = true,
        ratingRequired: Bool = false,
        placesEnabled: Bool = false,
        placesRequired: Bool = false
    ) {
        self.fields = fields
        self.ratingEnabled = ratingEnabled
        self.ratingRequired = ratingRequired
        self.placesEnabled = placesEnabled
        self.placesRequired = placesEnabled && placesRequired
    }

    /// The Field with `id`, or `nil` when the Schema has none — e.g. it's been deleted since.
    func field(_ id: FieldDraft.ID) -> FieldDraft? {
        fields.first { $0.id == id }
    }

    /// Appends a new Field of the given type at the end of the Schema and returns its id.
    @discardableResult
    mutating func addField(type: FieldType) -> FieldDraft.ID {
        let field = FieldDraft(type: type, position: fields.count)
        fields.append(field)
        return field.id
    }

    /// Replaces the Field matching `field.id` with `field`. No-op if the id isn't present. Once a
    /// Field has values (`hasValues == true`), its Type is locked: an incoming Type change is
    /// dropped and every other change in the same call still applies — `widenToMultiSelect(_:)`
    /// is the only method that can move a Field's Type past that point.
    mutating func updateField(_ field: FieldDraft) {
        guard let index = fields.firstIndex(where: { $0.id == field.id }) else { return }
        var updated = field
        if fields[index].hasValues {
            updated.type = fields[index].type
        }
        fields[index] = updated
    }

    /// Widens a Single-Select Field to Multi-Select — the one Type change CONTEXT.md's Field
    /// entry permits once a Field already has values, since no Entry can lose anything to it.
    /// No-op for any Field that isn't currently Single-Select.
    mutating func widenToMultiSelect(_ id: FieldDraft.ID) {
        guard let index = fields.firstIndex(where: { $0.id == id }) else { return }
        guard fields[index].type == .singleSelect else { return }
        fields[index].type = .multiSelect
    }

    /// Removes a Field outright. Field soft-delete has no in-product restore, unlike an Option,
    /// so there is no corresponding "undelete".
    mutating func deleteField(_ id: FieldDraft.ID) {
        fields.removeAll { $0.id == id }
        renumberPositions()
    }

    /// Retires the Option matching `id`: sets `retired = true`, so it leaves the picker offered to
    /// new Entries while staying visible (struck-through) in the builder — the Entries that already
    /// hold it are untouched. Used instead of deleting an in-use Option outright; an Option that
    /// isn't in use deletes outright instead, with no SchemaDraft method involved. No-op if no
    /// Option with that id is present on any Field.
    mutating func retireOption(_ id: FieldOptionDraft.ID) {
        guard let (fieldIndex, optionIndex) = locateOption(id) else { return }
        fields[fieldIndex].options[optionIndex].retired = true
    }

    /// Un-retires the Option matching `id`. If a live (non-retired) Option has since taken its
    /// name, this merges instead: the restored Option absorbs that live twin — the twin is dropped
    /// from the Field and the restored Option's `inUse` reflects either having held Entries, since
    /// both now point at the one restored Option. No-op if no Option with that id is present on any
    /// Field.
    mutating func restoreOption(_ id: FieldOptionDraft.ID) {
        guard let (fieldIndex, optionIndex) = locateOption(id) else { return }

        var restored = fields[fieldIndex].options[optionIndex]
        restored.retired = false

        if let collisionIndex = fields[fieldIndex].liveOptionIndex(named: restored.name, excluding: id) {
            restored.inUse = restored.inUse || fields[fieldIndex].options[collisionIndex].inUse
            fields[fieldIndex].options.remove(at: collisionIndex)
        }

        guard let updatedIndex = fields[fieldIndex].options.firstIndex(where: { $0.id == id }) else { return }
        fields[fieldIndex].options[updatedIndex] = restored
    }

    /// Moves the Field at `sourceIndex` to `destinationIndex`, renumbering every Field's
    /// `position` to match its new place in the array.
    mutating func moveField(from sourceIndex: Int, to destinationIndex: Int) {
        guard fields.indices.contains(sourceIndex) else { return }
        let field = fields.remove(at: sourceIndex)
        let clampedDestination = min(max(destinationIndex, 0), fields.count)
        fields.insert(field, at: clampedDestination)
        renumberPositions()
    }

    /// Moves the Field `id` into the place `targetID` holds now — before it when moving up, after
    /// it when moving down — which is where a drag dropped onto `targetID`'s card means. Returns
    /// `false`, changing nothing, if either id isn't present.
    @discardableResult
    mutating func moveField(_ id: FieldDraft.ID, toPlaceOf targetID: FieldDraft.ID) -> Bool {
        guard let sourceIndex = fields.firstIndex(where: { $0.id == id }),
            let targetIndex = fields.firstIndex(where: { $0.id == targetID })
        else { return false }
        moveField(from: sourceIndex, to: targetIndex)
        return true
    }

    private mutating func renumberPositions() {
        for index in fields.indices {
            fields[index].position = index
        }
    }

    /// Finds the Field holding the Option matching `id`, and that Option's index within it.
    /// `nil` if no Field's `options` contains it.
    private func locateOption(_ id: FieldOptionDraft.ID) -> (fieldIndex: Int, optionIndex: Int)? {
        guard let fieldIndex = fields.firstIndex(where: { field in field.options.contains { $0.id == id } }),
            let optionIndex = fields[fieldIndex].options.firstIndex(where: { $0.id == id })
        else { return nil }
        return (fieldIndex, optionIndex)
    }

    /// Turns this List's Rating on or off. Turning it off also clears `ratingRequired` — can't
    /// require something that's off.
    mutating func setRatingEnabled(_ isEnabled: Bool) {
        ratingEnabled = isEnabled
        if !isEnabled {
            ratingRequired = false
        }
    }

    /// Requires (or stops requiring) a Rating on every Entry. No-op while Rating itself is off.
    mutating func setRatingRequired(_ isRequired: Bool) {
        guard ratingEnabled else { return }
        ratingRequired = isRequired
    }

    /// Turns Places on or off for this List. Off hides the Places Entries hold without discarding
    /// them, as with Ratings (ADR-0002), and clears `placesRequired` — can't require something
    /// that's off.
    mutating func setPlacesEnabled(_ isEnabled: Bool) {
        placesEnabled = isEnabled
        if !isEnabled {
            placesRequired = false
        }
    }

    /// Requires (or stops requiring) a Place on every Entry. No-op while Places are off. Entries
    /// already recorded without one are left as they are (ADR-0002).
    mutating func setPlacesRequired(_ isRequired: Bool) {
        guard placesEnabled else { return }
        placesRequired = isRequired
    }

    /// Blocking issues that gate whether this draft is savable: a blank Field name, or a
    /// Single-Select/Multi-Select Field with zero live Options. Every other rule (Type lock and
    /// so on) arrives with the tickets that add those behaviours.
    func validate() -> [SchemaDraftIssue] {
        var issues: [SchemaDraftIssue] = []
        for field in fields {
            if field.trimmedName.isEmpty {
                issues.append(.blankFieldName(fieldID: field.id))
            }
            if field.type.needsOptions && field.options.allSatisfy(\.retired) {
                issues.append(.noLiveOptions(fieldID: field.id))
            }
        }
        return issues
    }
}
