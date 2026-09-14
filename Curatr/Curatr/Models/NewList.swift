import Foundation

/// The List-level information `SchemaRepository.create` needs alongside a `SchemaDraft` to bring
/// a brand-new List into existence. Collecting this (Name, description, Visibility) is
/// `CreateListFlowView`'s concern, not the Schema builder's — this is just the shape the flow
/// hands off.
struct NewList: Equatable, Sendable {
    var name: String
    var description: String = ""
    var visibility: Visibility = .private
    /// An SF Symbol name, picked from `IconPickerModalView.options`. Optional — a List needs no
    /// icon to be created; unset renders as a plain "+" placeholder wherever it's shown.
    var icon: String?
}
