import Foundation

/// Where an Entry happened (CONTEXT.md, Place): a snapshot taken when it was picked, so a place that
/// later renames or closes leaves the Entry as recorded. Always a point; a name and an address only
/// where known. It belongs to the Entry, not to a Field (ADR-0010).
///
/// Codable in exactly the shape `save_entry`/`update_entry` take and `load_entries` returns — the
/// synthesized conformance leaves a missing name or address out, which the server reads as none.
struct Place: Hashable, Codable, Sendable {
    var latitude: Double
    var longitude: Double
    var name: String?
    var address: String?

    /// What the Place is called wherever it's shown: its name, else its address, else — a spot
    /// with neither — "Dropped spot".
    var title: String {
        name ?? address ?? "Dropped spot"
    }

    /// The line under `title`: the address, when the name took the title.
    var subtitle: String? {
        name == nil ? nil : address
    }
}
