import Foundation

/// One List as the List browser shows it: which List, and its identity (ADR-0008) — never its
/// Schema, which the browser has no use for and which only `SchemaRepository.load` assembles.
struct ListSummary: Identifiable, Equatable, Sendable {
    let id: ListID
    var details: ListDetails
}
