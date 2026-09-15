import Foundation

/// An in-memory, in-progress Schema: an ordered collection of Fields plus the List's Rating
/// configuration. Pure Swift — no SwiftUI, no networking, no persistence. The one seam both the
/// create-List and edit-List flows route through; every mutation Curatr can make to a Schema is
/// expressed here, so the UI layer stays a thin renderer over it.
struct SchemaDraft: Equatable, Sendable {
    private(set) var fields: [FieldDraft]
    private(set) var ratingEnabled: Bool
    private(set) var ratingRequired: Bool

    init(fields: [FieldDraft] = [], ratingEnabled: Bool = true, ratingRequired: Bool = false) {
        self.fields = fields
        self.ratingEnabled = ratingEnabled
        self.ratingRequired = ratingRequired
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

    /// Moves the Field at `sourceIndex` to `destinationIndex`, renumbering every Field's
    /// `position` to match its new place in the array.
    mutating func moveField(from sourceIndex: Int, to destinationIndex: Int) {
        guard fields.indices.contains(sourceIndex) else { return }
        let field = fields.remove(at: sourceIndex)
        let clampedDestination = min(max(destinationIndex, 0), fields.count)
        fields.insert(field, at: clampedDestination)
        renumberPositions()
    }

    private mutating func renumberPositions() {
        for index in fields.indices {
            fields[index].position = index
        }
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
