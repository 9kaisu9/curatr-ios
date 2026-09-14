import Foundation

/// The List-level information `SchemaRepository.create` needs alongside a `SchemaDraft` to bring
/// a brand-new List into existence. Collecting this (the List's own name) is a separate screen's
/// concern, not the Schema builder's — this is just the shape the builder hands off.
struct NewList: Equatable, Sendable {
    var name: String
}
