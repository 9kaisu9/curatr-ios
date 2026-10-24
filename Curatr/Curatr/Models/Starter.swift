import Foundation

/// A ready-made Name, icon and Schema offered to an Account that owns no Lists, filling in Create
/// List (#179). Never stored: a List made from one is an ordinary List with no link back to it, so
/// changing a Starter here never reaches a List already made from it.
///
/// One familiar Starter so the idea clicks, five unusual ones so it's clear Curatr rates anything.
/// Between them they show every Field Type plus Rating and Place, and require as little as they
/// can, so a first Entry never fights the user.
struct Starter: Identifiable, Sendable {
    let name: String
    let icon: ListIcon
    private let makeSchema: @Sendable () -> SchemaDraft

    var id: String { name }

    /// Built fresh on every read, so two Lists made from the same Starter never share a Field id.
    var schema: SchemaDraft { makeSchema() }

    private init(name: String, icon: ListIcon, schema: @escaping @Sendable () -> SchemaDraft) {
        self.name = name
        self.icon = icon
        self.makeSchema = schema
    }

    static let all: [Starter] = [
        Starter(name: "Restaurants", icon: symbol("fork.knife", on: .orange)) {
            schema(placesEnabled: true, placesRequired: true, fields: [
                .singleSelect("Cuisine", ["Italian", "Japanese", "Vietnamese", "Mexican", "Indian", "Other"]),
                .singleSelect("Price", ["€", "€€", "€€€", "€€€€"]),
                .multiSelect("Good for", ["Date night", "Groups", "Solo", "Kids"]),
                .text("What I had"),
                .date("Visited"),
                .boolean("Would go back"),
            ])
        },
        Starter(name: "Daily Journal", icon: symbol("book", on: .blue)) {
            schema(fields: [
                .date("Date", required: true),
                .singleSelect("Mood", ["Great", "Good", "Okay", "Low", "Rough"]),
                .multiSelect("Did today", ["Work", "Sport", "Friends", "Family", "Outdoors", "Rest"]),
                .number("Hours slept", 0...24),
                .text("Grateful for"),
                .photo("Photos"),
            ])
        },
        Starter(name: "Chocolate Bars", icon: symbol("square.grid.3x3.fill", on: .red)) {
            schema(fields: [
                .text("Brand"),
                .singleSelect("Type", ["Dark", "Milk", "White", "Ruby"]),
                .number("Cocoa %", 0...100),
                .multiSelect("Flavours", ["Nuts", "Caramel", "Fruit", "Sea salt", "Mint", "Plain"]),
                .number("Price"),
                .boolean("Buy again"),
            ])
        },
        Starter(name: "Public Toilets", icon: symbol("toilet", on: .teal)) {
            schema(placesEnabled: true, placesRequired: true, fields: [
                .boolean("Free"),
                .singleSelect("Cleanliness", ["Spotless", "Fine", "Grim"]),
                .multiSelect("Has", ["Accessible", "Baby changing", "Gender-neutral", "Soap", "Paper"]),
                .date("Visited"),
                .photo("Photos"),
            ])
        },
        Starter(name: "Concerts", icon: symbol("music.note", on: .purple)) {
            schema(placesEnabled: true, fields: [
                .date("Date", required: true),
                .singleSelect("Genre", ["Rock", "Pop", "Electronic", "Hip-hop", "Jazz", "Classical", "Other"]),
                .text("With"),
                .text("Best song"),
                .number("Ticket price"),
                .photo("Photos"),
                .boolean("Would see again"),
            ])
        },
        Starter(name: "Dogs I've Met", icon: symbol("pawprint", on: .yellow)) {
            schema(placesEnabled: true, fields: [
                .text("Breed"),
                .singleSelect("Size", ["Tiny", "Small", "Medium", "Large", "Huge"]),
                .multiSelect("Vibe", ["Fluffy", "Zoomies", "Gentle", "Derpy", "Shy"]),
                .boolean("Got to pet"),
                .date("Met on"),
            ])
        },
    ]

    private static func symbol(_ name: String, on background: ListIconColor) -> ListIcon {
        .symbol(name: name, iconColor: .white, backgroundColor: background)
    }

    /// Rating is on in every Starter and never required.
    private static func schema(placesEnabled: Bool = false, placesRequired: Bool = false, fields: [Field]) -> SchemaDraft {
        SchemaDraft(
            fields: fields.enumerated().map { $1.draft(position: $0) },
            ratingEnabled: true,
            placesEnabled: placesEnabled,
            placesRequired: placesRequired
        )
    }

    /// One Field as a Starter spells it, turned into a `FieldDraft` with fresh ids when used.
    private struct Field {
        let name: String
        let type: FieldType
        var required = false
        var options: [String] = []
        var bounds: ClosedRange<Double>?

        static func text(_ name: String) -> Field { Field(name: name, type: .text) }
        static func date(_ name: String, required: Bool = false) -> Field { Field(name: name, type: .date, required: required) }
        static func boolean(_ name: String) -> Field { Field(name: name, type: .boolean) }
        static func photo(_ name: String) -> Field { Field(name: name, type: .photo) }
        static func number(_ name: String, _ bounds: ClosedRange<Double>? = nil) -> Field {
            Field(name: name, type: .number, bounds: bounds)
        }
        static func singleSelect(_ name: String, _ options: [String]) -> Field {
            Field(name: name, type: .singleSelect, options: options)
        }
        static func multiSelect(_ name: String, _ options: [String]) -> Field {
            Field(name: name, type: .multiSelect, options: options)
        }

        func draft(position: Int) -> FieldDraft {
            FieldDraft(
                name: name,
                type: type,
                isRequired: required,
                options: options.map { FieldOptionDraft(name: $0) },
                lowerBound: bounds?.lowerBound,
                upperBound: bounds?.upperBound,
                position: position
            )
        }
    }
}
