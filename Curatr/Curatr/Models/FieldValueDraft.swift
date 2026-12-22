import Foundation

/// One Field's value on an `EntryDraft`, keyed by the `FieldDraft` it belongs to.
struct FieldValueDraft: Identifiable, Equatable, Sendable {
    let fieldID: FieldDraft.ID
    private(set) var value: FieldValue?
    /// Whether Voice Entry extraction proposed this value and the user hasn't touched it since —
    /// UI metadata driving the "proposed vs. confirmed" visual distinction. Not a domain concept:
    /// nothing in `CONTEXT.md` distinguishes a proposed value from a typed one once saved.
    private(set) var wasProposedByVoice: Bool

    var id: FieldDraft.ID { fieldID }

    init(fieldID: FieldDraft.ID, value: FieldValue? = nil, wasProposedByVoice: Bool = false) {
        self.fieldID = fieldID
        self.value = value
        self.wasProposedByVoice = wasProposedByVoice
    }

    /// Sets this value as the user's own — typing it, or confirming/editing a voice proposal —
    /// which always clears `wasProposedByVoice`, even when the new value is `nil`.
    mutating func setValue(_ newValue: FieldValue?) {
        value = newValue
        wasProposedByVoice = false
    }

    /// Sets this value as one Voice Entry extraction proposed, flagged as such until the user
    /// edits it via `setValue(_:)`.
    mutating func setProposedValue(_ newValue: FieldValue?) {
        value = newValue
        wasProposedByVoice = true
    }
}
