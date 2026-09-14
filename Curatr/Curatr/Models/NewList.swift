import Foundation

/// The List-level information `SchemaRepository.create` needs alongside a `SchemaDraft` to bring
/// a brand-new List into existence. Collecting this (the List's Name and description) is
/// `NewListView`'s concern, not the Schema builder's — this is just the shape the builder hands
/// off. Visibility isn't part of this shape: per CONTEXT.md's List entry, a new List always
/// starts Private, decided afterward in the List's own settings rather than at creation.
struct NewList: Equatable, Sendable {
    var name: String
    var description: String = ""
}
