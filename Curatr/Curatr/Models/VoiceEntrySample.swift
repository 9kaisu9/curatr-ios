import Foundation

/// The sentence an empty List suggests saying — "This one, 8 out of 10, Italian, €€" — read off
/// its own Schema, so it fits a List built from scratch as well as one from a Starter (#179). A
/// saved List has no link back to its Starter, so nothing here is hand-written per Starter.
///
/// It walks the List in the same order `VoiceEntryPrompt` does — Name, Rating, Place, then each
/// Field — and stops after `maxValues` things, so it reads like something a person would say
/// rather than a form read aloud. Deterministic, so screenshots and tests are stable.
struct VoiceEntrySample: Equatable {
    private static let maxValues = 4

    let sentence: String

    init(schema: SchemaDraft) {
        var parts: [String] = []
        if schema.ratingEnabled { parts.append("8 out of 10") }
        if schema.placesEnabled { parts.append("near the station") }
        var saidADate = false
        for field in schema.fields {
            guard let spoken = Self.spoken(field, saidADate: &saidADate) else { continue }
            parts.append(spoken)
        }
        sentence = (["This one"] + parts.prefix(Self.maxValues)).joined(separator: ", ")
    }

    /// How a value for `field` would be said, or `nil` when it's left out: Photos can't be spoken,
    /// Text has no stand-in that reads as speech, and a second Date would only repeat "yesterday".
    private static func spoken(_ field: FieldDraft, saidADate: inout Bool) -> String? {
        // A range in brackets — "Heat (1–10)" — is for reading, not saying.
        let name = field.trimmedName.lowercased()
            .replacingOccurrences(of: #"\s*\([^)]*\)$"#, with: "", options: .regularExpression)
        switch field.type {
        case .singleSelect, .multiSelect:
            return field.options.first { !$0.retired }?.name
        case .number:
            // "Cocoa %" is said "cocoa 30%", not "cocoa % 30".
            if name.hasSuffix("%") {
                let stem = name.dropLast().trimmingCharacters(in: .whitespaces)
                return "\(stem) \(number(within: field))%"
            }
            return "\(name) \(number(within: field))"
        case .boolean:
            return name
        case .date:
            guard !saidADate else { return nil }
            saidADate = true
            return "yesterday"
        case .text, .photo:
            return nil
        }
    }

    /// Three-tenths of the way up a bounded range — a believable value rather than an edge — or a
    /// plain 12, nudged inside whichever single bound there is.
    private static func number(within field: FieldDraft) -> Int {
        switch (field.lowerBound, field.upperBound) {
        case let (lower?, upper?):
            return Int((lower + (upper - lower) * 0.3).rounded())
        case let (lower?, nil):
            return Int(max(12, lower).rounded(.up))
        case let (nil, upper?):
            return Int(min(12, upper).rounded(.down))
        case (nil, nil):
            return 12
        }
    }
}
