import Foundation

/// What AI suggests for a List from the user's description of it, spoken or typed (#245; CONTEXT.md,
/// List Proposal). It fills in Create List as a Starter does, through a `ListPrefill`, and is never
/// stored: the List saved from it is an ordinary List with no link back. Already checked on the
/// server against what Create List accepts, so it holds at most 8 Fields, each Select with Options
/// and each Number's bounds the right way round.
struct ListProposal: Equatable, Sendable {
    struct Field: Equatable, Sendable {
        let name: String
        let type: FieldType
        var options: [String] = []
        var lowerBound: Double?
        var upperBound: Double?
    }

    /// May be empty, when only Fields were proposed.
    let name: String
    /// A symbol from `ListSymbolCatalog`, or `nil` to leave the icon for the user — never a photo.
    let symbol: String?
    let description: String
    let ratingEnabled: Bool
    let placesEnabled: Bool
    let fields: [Field]
}

/// What fills in Create List: a Starter's or a List Proposal's Name, icon, card colour and Schema,
/// every bit of it editable. Visibility and Writing Style are never part of it, so they stay at the
/// builder's defaults, or as the user set them.
struct ListPrefill {
    let name: String
    let icon: ListIcon?
    let cardColor: ListColor
    /// `nil` leaves the description as it is: a Starter has none of its own.
    let description: String?
    private let makeSchema: () -> SchemaDraft

    /// Built fresh on every read, so two Lists filled in from the same one never share a Field id.
    var schema: SchemaDraft { makeSchema() }

    init(starter: Starter) {
        name = starter.name
        icon = starter.icon
        cardColor = starter.cardColor
        description = nil
        makeSchema = { starter.schema }
    }

    /// The card is left white and nothing is required: AI chooses neither (#245).
    init(proposal: ListProposal) {
        name = ListDetails.capped(name: proposal.name)
        icon = proposal.symbol.map { .symbol(name: $0) }
        cardColor = .defaultCard
        description = proposal.description
        makeSchema = {
            SchemaDraft(
                fields: proposal.fields.enumerated().map { position, field in
                    FieldDraft(
                        name: field.name,
                        type: field.type,
                        options: field.type.needsOptions ? field.options.map { FieldOptionDraft(name: $0) } : [],
                        lowerBound: field.type == .number ? field.lowerBound : nil,
                        upperBound: field.type == .number ? field.upperBound : nil,
                        position: position
                    )
                },
                ratingEnabled: proposal.ratingEnabled,
                placesEnabled: proposal.placesEnabled
            )
        }
    }
}
