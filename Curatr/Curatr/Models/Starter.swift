import Foundation

/// A ready-made Name, icon and Schema offered to an Account that owns no Lists, filling in Create
/// List (#179). Never stored: a List made from one is an ordinary List with no link back to it, so
/// changing a Starter here never reaches a List already made from it.
///
/// One familiar Starter so the idea clicks, then many unusual ones so it's clear Curatr rates anything.
/// Between them they show every Field Type plus Rating and Place, and require as little as they
/// can, so a first Entry never has to fight them.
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
                .price,
                .multiSelect("Good for", ["Date night", "Groups", "Solo", "Kids"]),
                .text("Description"),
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
                .text("Description"),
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
                .price,
                .boolean("Buy again"),
            ])
        },
        Starter(name: "Public Toilets", icon: symbol("toilet", on: .teal)) {
            schema(placesEnabled: true, placesRequired: true, fields: [
                .text("Description"),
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
                .singleSelect("Ticket price", priceLevels),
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
                .text("Description"),
            ])
        },
        Starter(name: "Hot Sauces", icon: symbol("flame", on: .red)) {
            schema(fields: [
                .text("Brand"),
                .number("Heat (1–10)", 1...10),
                .singleSelect("Pepper", ["Jalapeño", "Habanero", "Chipotle", "Scotch bonnet", "Ghost", "Other"]),
                .multiSelect("Flavour", ["Smoky", "Fruity", "Garlicky", "Vinegary", "Sweet"]),
                .boolean("Buy again"),
            ])
        },
        Starter(name: "Swimming Spots", icon: symbol("figure.pool.swim", on: .blue)) {
            schema(placesEnabled: true, placesRequired: true, fields: [
                .singleSelect("Type", ["Lake", "Sea", "River", "Pool"]),
                .number("Water temp (°C)", 0...35),
                .multiSelect("Has", ["Showers", "Lifeguard", "Café", "Shade", "Toilets"]),
                .text("Description"),
                .date("Last swim"),
                .boolean("Crowded"),
                .photo("Photos"),
            ])
        },
        Starter(name: "Hikes", icon: symbol("mountain.2", on: .green)) {
            schema(placesEnabled: true, fields: [
                .number("Distance (km)", 0...100),
                .singleSelect("Difficulty", ["Easy", "Moderate", "Hard"]),
                .multiSelect("Highlights", ["Views", "Waterfall", "Forest", "Summit", "Lake"]),
                .text("Description"),
                .date("Hiked on"),
                .boolean("Dog-friendly"),
                .photo("Photos"),
            ])
        },
        Starter(name: "Board Games", icon: symbol("dice", on: .purple)) {
            schema(fields: [
                .singleSelect("Kind", ["Strategy", "Party", "Co-op", "Card", "Family"]),
                .number("Players", 1...10),
                .text("Who won"),
                .date("Played on"),
                .boolean("Play again"),
                .text("Description"),
            ])
        },
        Starter(name: "Döner", icon: symbol("takeoutbag.and.cup.and.straw", on: .orange)) {
            schema(placesEnabled: true, fields: [
                .singleSelect("Filling", ["Chicken", "Veal", "Beef", "Veggie", "Halloumi"]),
                .multiSelect("Sauce", ["Garlic", "Herb", "Spicy", "Yoghurt"]),
                .price,
                .text("Description"),
                .date("Visited"),
                .boolean("Would go back"),
            ])
        },
        Starter(name: "Sunsets", icon: symbol("sun.horizon", on: .pink)) {
            schema(placesEnabled: true, fields: [
                .date("Watched on"),
                .singleSelect("Sky", ["Clear", "Some clouds", "Dramatic"]),
                .multiSelect("Colours", ["Pink", "Orange", "Purple", "Red", "Gold"]),
                .text("With"),
                .boolean("Worth the trip"),
                .photo("Photos"),
            ])
        },
        Starter(name: "Ice Cream", icon: symbol("snowflake", on: .pink)) {
            schema(placesEnabled: true, fields: [
                .multiSelect("Flavours", ["Vanilla", "Chocolate", "Pistachio", "Strawberry", "Stracciatella", "Sorbet"]),
                .singleSelect("Cone or cup", ["Cone", "Cup"]),
                .number("Scoops", 1...5),
                .price,
                .text("Description"),
                .boolean("Would go back"),
            ])
        },
        Starter(name: "Playgrounds", icon: symbol("figure.play", on: .green)) {
            schema(placesEnabled: true, placesRequired: true, fields: [
                .singleSelect("Ages", ["Toddlers", "Kids", "All ages"]),
                .multiSelect("Has", ["Swings", "Slide", "Sandpit", "Water play", "Toilets", "Shade"]),
                .boolean("Fenced"),
                .text("Description"),
                .date("Visited"),
                .photo("Photos"),
            ])
        },
        Starter(name: "Street Art", icon: symbol("paintbrush", on: .yellow)) {
            schema(placesEnabled: true, placesRequired: true, fields: [
                .text("Artist"),
                .singleSelect("Style", ["Mural", "Graffiti", "Stencil", "Mosaic", "Sculpture"]),
                .multiSelect("Colours", ["Black and white", "Bright", "Pastel", "Neon"]),
                .date("Spotted on"),
                .boolean("Still there"),
                .photo("Photos"),
            ])
        },
        Starter(name: "Croissants", icon: symbol("birthday.cake", on: .orange)) {
            schema(placesEnabled: true, fields: [
                .text("Bakery"),
                .singleSelect("Kind", ["Plain", "Almond", "Chocolate", "Other"]),
                .number("Flakiness (1–10)", 1...10),
                .multiSelect("Best with", ["Coffee", "Jam", "Butter", "Nothing"]),
                .price,
                .boolean("Would go back"),
            ])
        },
        Starter(name: "Museums", icon: symbol("building.columns", on: .teal)) {
            schema(placesEnabled: true, fields: [
                .singleSelect("Kind", ["Art", "History", "Science", "Other"]),
                .multiSelect("Good for", ["Kids", "Rainy days", "Dates", "Solo"]),
                .text("Highlights"),
                .date("Visited"),
                .boolean("Free"),
                .photo("Photos"),
            ])
        },
        Starter(name: "Running Routes", icon: symbol("figure.run", on: .blue)) {
            schema(placesEnabled: true, fields: [
                .number("Distance (km)", 0...50),
                .singleSelect("Surface", ["Road", "Trail", "Track", "Mixed"]),
                .multiSelect("Has", ["Water fountain", "Toilets", "Lights", "Shade"]),
                .text("Description"),
                .date("Last run"),
                .boolean("Loop"),
            ])
        },
    ]

    /// Every price is a level, never money: a currency would only be right in one country, and a
    /// number would read as a second Rating.
    private static let priceLevels = ["Low", "Medium", "High"]

    private static func symbol(_ name: String, on background: ListIconColor) -> ListIcon {
        .symbol(name: name, iconColor: .white, backgroundColor: background)
    }

    /// Rating is on in every Starter and never required.
    private static func schema(placesEnabled: Bool = false, placesRequired: Bool = false, fields: [FieldSpec]) -> SchemaDraft {
        SchemaDraft(
            fields: fields.enumerated().map { $1.draft(position: $0) },
            ratingEnabled: true,
            placesEnabled: placesEnabled,
            placesRequired: placesRequired
        )
    }

    /// One Field as a Starter spells it, turned into a `FieldDraft` with fresh ids when used.
    private struct FieldSpec {
        let name: String
        let type: FieldType
        var required = false
        var options: [String] = []
        var bounds: ClosedRange<Double>?

        static func text(_ name: String) -> FieldSpec { FieldSpec(name: name, type: .text) }
        static func date(_ name: String, required: Bool = false) -> FieldSpec { FieldSpec(name: name, type: .date, required: required) }
        static func boolean(_ name: String) -> FieldSpec { FieldSpec(name: name, type: .boolean) }
        static func photo(_ name: String) -> FieldSpec { FieldSpec(name: name, type: .photo) }
        static func number(_ name: String, _ bounds: ClosedRange<Double>? = nil) -> FieldSpec {
            FieldSpec(name: name, type: .number, bounds: bounds)
        }
        static func singleSelect(_ name: String, _ options: [String]) -> FieldSpec {
            FieldSpec(name: name, type: .singleSelect, options: options)
        }
        static func multiSelect(_ name: String, _ options: [String]) -> FieldSpec {
            FieldSpec(name: name, type: .multiSelect, options: options)
        }
        static var price: FieldSpec { singleSelect("Price", priceLevels) }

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
