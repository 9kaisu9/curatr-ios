import Foundation

/// One Field as held by a `SchemaDraft` while it is being built or edited.
struct FieldDraft: Identifiable, Equatable, Sendable {
    let id: UUID
    var name: String
    var type: FieldType
    var isRequired: Bool
    var options: [FieldOptionDraft]
    var lowerBound: Double?
    var upperBound: Double?
    /// This Field's position in the Schema's ordered Field list, kept in sync by
    /// `SchemaDraft.moveField(from:to:)` and every other mutation that changes the list's shape.
    var position: Int
    /// Load-time-only metadata, present only when editing an existing Schema: whether any Entry
    /// has ever written a value into this Field. Always `false` on a brand-new, unsaved List.
    var hasValues: Bool
    /// Load-time-only metadata: how many of the List's Entries currently have no value here.
    /// Only meaningful once `isRequired` is being newly set to `true`. Always `0` on a
    /// brand-new, unsaved List.
    var missingCount: Int

    init(
        id: UUID = UUID(),
        name: String = "",
        type: FieldType,
        isRequired: Bool = false,
        options: [FieldOptionDraft] = [],
        lowerBound: Double? = nil,
        upperBound: Double? = nil,
        position: Int,
        hasValues: Bool = false,
        missingCount: Int = 0
    ) {
        self.id = id
        self.name = name
        self.type = type
        self.isRequired = isRequired
        self.options = options
        self.lowerBound = lowerBound
        self.upperBound = upperBound
        self.position = position
        self.hasValues = hasValues
        self.missingCount = missingCount
    }

    var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// The name shown wherever this Field is displayed: its own name once given one,
    /// or "Field #N" (1-based on `position`) while it's still unnamed.
    var displayName: String {
        trimmedName.isEmpty ? "Field #\(position + 1)" : trimmedName
    }

    /// The non-blocking note the builder shows when this Field has just been marked Required in
    /// the current editing session, naming how many Entries currently have no value here — `nil`
    /// when there's nothing to say. Informative only: it never gates the Required toggle itself.
    var missingValuesNote: String? {
        guard missingCount > 0 else { return nil }
        let subject = missingCount == 1 ? "1 Entry has" : "\(missingCount) Entries have"
        return "\(subject) no \(displayName). They'll need one the next time they're edited."
    }

    /// The index of a live (non-retired) Option named `name` on this Field, other than `excluding`
    /// — the collision `SchemaDraft.restoreOption(_:)` merges into, and what a restore confirmation
    /// checks for before asking. `nil` when no such Option exists.
    func liveOptionIndex(named name: String, excluding id: FieldOptionDraft.ID) -> Int? {
        options.firstIndex { $0.id != id && $0.name == name && !$0.retired }
    }
}
