import Foundation

/// The symbols a List can take as its icon (#274): SF Symbol names, grouped by theme for the icon
/// picker, each with a plain name and a few words to find it by, since nobody searches for
/// "fork.knife". A List stores the bare name; `canonical(_:)` maps the names older Lists hold onto
/// the symbol the picker offers now.
enum ListSymbolCatalog {
    struct Symbol: Hashable, Sendable {
        /// The SF Symbol's name, as a List stores it.
        let name: String
        /// What it shows, in plain words.
        let label: String
        /// More words it's found by.
        let keywords: [String]
    }

    struct Section: Hashable, Sendable {
        let title: String
        let symbols: [Symbol]
    }

    /// Every symbol, in the order the picker shows them.
    static var all: [Symbol] { sections.flatMap(\.symbols) }

    /// The symbols `query` describes, in picker order: those whose name, label or keywords contain
    /// it, ignoring case. An empty query finds everything.
    static func search(_ query: String) -> [Symbol] {
        let query = query.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return all }
        return all.filter { symbol in
            ([symbol.name, symbol.label] + symbol.keywords).contains { $0.localizedCaseInsensitiveContains(query) }
        }
    }

    /// The picker's symbol a stored name stands for: itself if offered, else the symbol it is the
    /// filled version of (`car.fill` is `car`), else `nil` for a name the picker doesn't know.
    static func canonical(_ name: String) -> String? {
        if names.contains(name) { return name }
        let unfilled = name.hasSuffix(".fill") ? String(name.dropLast(".fill".count)) : name
        return names.contains(unfilled) ? unfilled : nil
    }

    /// What `name` shows, in plain words: its label in the picker (through `canonical(_:)`), or the
    /// bare name for one the picker doesn't offer.
    static func label(for name: String) -> String {
        canonical(name).flatMap { labels[$0] } ?? name
    }

    private static let names = Set(all.map(\.name))
    private static let labels = Dictionary(uniqueKeysWithValues: all.map { ($0.name, $0.label) })

    private static func s(_ name: String, _ label: String, _ keywords: String = "") -> Symbol {
        Symbol(name: name, label: label, keywords: keywords.split(separator: " ").map(String.init))
    }

    static let sections: [Section] = [
        Section(title: "Favourites", symbols: [
            s("list.bullet", "List", "things items"),
            s("star", "Star", "favourite best top"),
            s("heart", "Heart", "love like favourite"),
            s("bookmark", "Bookmark", "saved later"),
            s("flag", "Flag", "goal country"),
            s("tag", "Tag", "label price"),
            s("pin", "Pin", "place saved"),
            s("crown", "Crown", "best king queen"),
            s("sparkles", "Sparkles", "magic special new"),
        ]),
        Section(title: "Food and Drink", symbols: [
            s("fork.knife", "Restaurant", "food dinner lunch eat meal cutlery"),
            s("cup.and.saucer", "Coffee", "cafe tea breakfast"),
            s("mug", "Mug", "coffee tea hot drink"),
            s("cup.and.heat.waves", "Hot Drink", "coffee tea cocoa"),
            s("wineglass", "Wine", "drink bar glass"),
            s("waterbottle", "Water Bottle", "drink"),
            s("birthday.cake", "Cake", "dessert birthday bakery sweet"),
            s("takeoutbag.and.cup.and.straw", "Takeaway", "fast food delivery takeout"),
            s("carrot", "Carrot", "vegetable veggie garden food"),
            s("fish", "Fish", "seafood sushi fishing"),
            s("frying.pan", "Frying Pan", "cooking recipe kitchen"),
            s("stove", "Stove", "cooking recipe kitchen"),
            s("refrigerator", "Fridge", "kitchen groceries"),
            s("popcorn", "Popcorn", "snack cinema movie"),
            s("square.grid.3x3.fill", "Chocolate", "sweet bar grid"),
        ]),
        Section(title: "Travel", symbols: [
            s("airplane", "Plane", "flight travel trip holiday"),
            s("car", "Car", "drive road trip"),
            s("bus", "Bus", "transport"),
            s("tram", "Tram", "transport"),
            s("train.side.front.car", "Train", "rail transport"),
            s("bicycle", "Bike", "bicycle cycling ride"),
            s("scooter", "Scooter", "ride"),
            s("sailboat", "Sailboat", "boat sailing sea"),
            s("ferry", "Ferry", "boat sea"),
            s("fuelpump", "Fuel", "petrol gas station"),
            s("suitcase", "Suitcase", "travel holiday luggage"),
            s("suitcase.rolling", "Luggage", "travel holiday suitcase"),
            s("map", "Map", "places travel"),
            s("globe", "Globe", "world countries travel"),
            s("location", "Location", "places nearby"),
            s("signpost.right", "Signpost", "directions route"),
            s("tent", "Tent", "camping outdoors"),
            s("mappin.and.ellipse", "Map Pin", "place spot location"),
            s("beach.umbrella", "Beach", "holiday sun summer"),
            s("binoculars", "Binoculars", "sights birdwatching"),
            s("ticket", "Ticket", "event show admission"),
        ]),
        Section(title: "Places and Home", symbols: [
            s("house", "House", "home"),
            s("building.2", "Buildings", "city office"),
            s("building", "Building", "city apartment"),
            s("building.columns", "Museum", "gallery bank culture"),
            s("tent.2", "Camp", "camping outdoors"),
            s("bed.double", "Bed", "hotel sleep bedroom"),
            s("sofa", "Sofa", "couch living room furniture"),
            s("chair.lounge", "Lounge Chair", "relax pool"),
            s("lamp.desk", "Desk Lamp", "study light"),
            s("lamp.floor", "Floor Lamp", "light furniture"),
            s("fireplace", "Fireplace", "cosy fire"),
            s("shower", "Shower", "bathroom"),
            s("bathtub", "Bath", "bathroom"),
            s("washer", "Washing Machine", "laundry"),
            s("toilet", "Toilet", "bathroom loo restroom"),
            s("door.left.hand.open", "Door", "entrance"),
            s("key", "Key", "home lock"),
            s("storefront", "Shop", "store market"),
        ]),
        Section(title: "Entertainment", symbols: [
            s("film", "Film", "movie cinema"),
            s("tv", "TV", "television show series"),
            s("gamecontroller", "Games", "video game console"),
            s("headphones", "Headphones", "music podcast audio"),
            s("music.note", "Music", "song concert"),
            s("music.mic", "Microphone", "karaoke singing podcast"),
            s("guitars", "Guitars", "music band"),
            s("pianokeys", "Piano", "music keys"),
            s("music.quarternote.3", "Song", "music tune"),
            s("radio", "Radio", "music station"),
            s("hifispeaker", "Speaker", "music sound"),
            s("theatermasks", "Theatre", "drama play show"),
            s("theatermask.and.paintbrush", "Arts", "theatre art culture"),
            s("camera", "Camera", "photo photography"),
            s("photo", "Photo", "picture image"),
            s("puzzlepiece", "Puzzle", "game jigsaw"),
            s("dice", "Dice", "board game"),
            s("paintpalette", "Palette", "art painting colour"),
            s("paintbrush", "Paintbrush", "art street"),
            s("book", "Book", "reading novel"),
            s("books.vertical", "Books", "reading library"),
            s("newspaper", "Newspaper", "news article"),
            s("magazine", "Magazine", "reading"),
        ]),
        Section(title: "Sport", symbols: [
            s("figure.run", "Running", "run jog exercise"),
            s("figure.walk", "Walking", "walk stroll"),
            s("figure.hiking", "Hiking", "hike trail walk"),
            s("figure.yoga", "Yoga", "exercise stretch"),
            s("figure.pool.swim", "Swimming", "swim pool"),
            s("figure.skiing.downhill", "Skiing", "ski snow winter"),
            s("figure.climbing", "Climbing", "boulder"),
            s("figure.surfing", "Surfing", "surf waves sea"),
            s("figure.golf", "Golf", "sport"),
            s("figure.dance", "Dance", "dancing club"),
            s("figure.play", "Playground", "play kids children"),
            s("sportscourt", "Court", "pitch stadium sport"),
            s("trophy", "Trophy", "win award best"),
            s("medal", "Medal", "win award"),
            s("basketball", "Basketball", "sport ball"),
            s("football", "American Football", "sport ball"),
            s("soccerball", "Football", "soccer sport ball"),
            s("tennisball", "Tennis", "sport ball"),
            s("baseball", "Baseball", "sport ball"),
            s("volleyball", "Volleyball", "sport ball beach"),
            s("dumbbell", "Gym", "weights workout fitness"),
            s("skateboard", "Skateboard", "skate"),
        ]),
        Section(title: "Nature and Weather", symbols: [
            s("leaf", "Leaf", "nature plant green"),
            s("tree", "Tree", "nature park forest"),
            s("camera.macro", "Flower", "plant garden"),
            s("mountain.2", "Mountains", "hike nature"),
            s("water.waves", "Waves", "sea water swim"),
            s("flame", "Fire", "hot spicy"),
            s("drop", "Drop", "water rain"),
            s("snowflake", "Snow", "winter cold ice"),
            s("sun.max", "Sun", "summer weather"),
            s("sun.horizon", "Sunset", "sunrise evening"),
            s("moon", "Moon", "night"),
            s("cloud", "Cloud", "weather"),
            s("cloud.rain", "Rain", "weather"),
            s("bolt", "Lightning", "storm energy"),
            s("rainbow", "Rainbow", "weather colour"),
            s("wind", "Wind", "weather"),
        ]),
        Section(title: "Animals", symbols: [
            s("pawprint", "Paw", "pet animal dog cat"),
            s("dog", "Dog", "pet puppy"),
            s("cat", "Cat", "pet kitten"),
            s("bird", "Bird", "birdwatching"),
            s("lizard", "Lizard", "reptile"),
            s("tortoise", "Tortoise", "turtle slow"),
            s("hare", "Rabbit", "bunny hare fast"),
            s("ant", "Ant", "insect bug"),
            s("ladybug", "Ladybird", "insect bug"),
        ]),
        Section(title: "Shopping", symbols: [
            s("cart", "Cart", "shopping groceries supermarket"),
            s("bag", "Bag", "shopping"),
            s("basket", "Basket", "shopping groceries"),
            s("handbag", "Handbag", "fashion"),
            s("gift", "Gift", "present birthday"),
            s("giftcard", "Gift Card", "voucher present"),
            s("creditcard", "Card", "payment money"),
            s("banknote", "Money", "cash budget"),
            s("tshirt", "T-Shirt", "clothes fashion"),
            s("shoe", "Shoe", "trainers sneakers fashion"),
            s("eyeglasses", "Glasses", "fashion"),
        ]),
        Section(title: "Work and Tech", symbols: [
            s("laptopcomputer", "Laptop", "computer work"),
            s("desktopcomputer", "Computer", "desktop work"),
            s("iphone", "Phone", "mobile app"),
            s("phone", "Call", "telephone"),
            s("wifi", "Wi-Fi", "internet"),
            s("keyboard", "Keyboard", "typing"),
            s("printer", "Printer", "office"),
            s("briefcase", "Work", "job business office"),
            s("graduationcap", "Graduation", "school university study"),
            s("studentdesk", "School", "study class"),
            s("backpack", "Backpack", "school bag travel"),
            s("pencil", "Pencil", "writing notes"),
            s("doc.text", "Document", "notes writing"),
            s("folder", "Folder", "files"),
            s("calendar", "Calendar", "dates events"),
            s("clock", "Clock", "time"),
            s("alarm", "Alarm", "time wake"),
            s("envelope", "Mail", "letter email"),
            s("paperplane", "Paper Plane", "send message"),
        ]),
        Section(title: "Health", symbols: [
            s("cross.case", "First Aid", "health medical"),
            s("pills", "Pills", "medicine health"),
            s("stethoscope", "Doctor", "health medical"),
            s("bandage", "Plaster", "bandage injury"),
            s("brain.head.profile", "Mind", "brain thinking mental"),
            s("lungs", "Lungs", "breathing health"),
        ]),
        Section(title: "People and Events", symbols: [
            s("person", "Person", "someone people"),
            s("person.2", "Two People", "friends couple people"),
            s("person.3", "Group", "friends people team"),
            s("figure.2.and.child.holdinghands", "Family", "kids children people"),
            s("figure.and.child.holdinghands", "Parent and Child", "kids children family"),
            s("stroller", "Baby", "pram kids family"),
            s("party.popper", "Party", "celebration event"),
            s("balloon", "Balloon", "party birthday"),
            s("balloon.2", "Balloons", "party birthday"),
        ]),
        Section(title: "Tools", symbols: [
            s("hammer", "Hammer", "diy tools build"),
            s("wrench.and.screwdriver", "Tools", "diy repair fix"),
            s("screwdriver", "Screwdriver", "diy tools"),
            s("scissors", "Scissors", "craft cut"),
            s("paperclip", "Paperclip", "office"),
            s("ruler", "Ruler", "measure"),
            s("lightbulb", "Idea", "lightbulb light"),
        ]),
    ]
}
