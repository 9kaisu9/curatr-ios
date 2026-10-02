import Foundation

/// One List as home and the List browser show it: which List, and its identity (ADR-0008) — never its
/// Schema, which the browser has no use for and which only `SchemaRepository.load` assembles.
struct ListSummary: Identifiable, Hashable, Sendable {
    let id: ListID
    var details: ListDetails
}
