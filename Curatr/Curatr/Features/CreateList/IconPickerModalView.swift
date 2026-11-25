import SwiftUI

/// The full icon-picker sheet, mirroring the RN reference's `IconPicker` modal: a header with a
/// close button, a search field, and a grid of icon options. Curatr renders SF Symbols where the
/// RN app renders Ionicons — the icon set is a curated equivalent, not a literal port, since the
/// two platforms don't share a symbol library. Every symbol is drawn in the List's own colours,
/// picked under its Name; tapping one picks it and closes the sheet.
struct IconPickerModalView: View {
    @Binding var selection: ListIcon?
    var cardColor: ListColor = .defaultCard
    var fontColor: ListColor = .defaultFont

    @Environment(\.dismiss) private var dismiss
    @State private var searchQuery = ""

    /// A curated set of SF Symbols covering the same categories as the RN reference's
    /// `ICON_OPTIONS` (food, travel, entertainment, sports, home, nature, work, and so on) —
    /// not a 1:1 port, since Ionicons and SF Symbols aren't the same library.
    // PROTOTYPE (#274): about 190 subjects, grouped by theme. Every name the old list had is kept.
    static let options: [String] = [
        "list.bullet", "star", "heart", "bookmark", "flag", "tag", "pin", "crown", "sparkles", "fork.knife",
        "cup.and.saucer", "mug", "wineglass", "birthday.cake", "takeoutbag.and.cup.and.straw", "carrot",
        "fish", "frying.pan", "stove", "refrigerator", "popcorn", "waterbottle", "cup.and.heat.waves",
        "airplane", "car", "bus", "tram", "bicycle", "scooter", "sailboat", "ferry", "train.side.front.car",
        "fuelpump", "suitcase", "suitcase.rolling", "map", "globe", "location", "signpost.right", "tent",
        "beach.umbrella", "binoculars", "ticket", "house", "building.2", "building.columns", "building",
        "tent.2", "bed.double", "sofa", "lamp.desk", "lamp.floor", "chair.lounge", "shower", "bathtub",
        "washer", "toilet", "key", "door.left.hand.open", "fireplace", "film", "tv", "gamecontroller",
        "headphones", "music.note", "music.mic", "guitars", "pianokeys", "theatermasks", "camera", "photo",
        "puzzlepiece", "dice", "paintpalette", "paintbrush", "book", "books.vertical", "newspaper",
        "magazine", "figure.run", "figure.walk", "figure.hiking", "figure.yoga", "figure.pool.swim",
        "figure.skiing.downhill", "figure.climbing", "figure.surfing", "figure.golf", "figure.dance",
        "sportscourt", "trophy", "medal", "basketball", "football", "soccerball", "tennisball", "baseball",
        "volleyball", "dumbbell", "skateboard", "leaf", "tree", "flame", "drop", "snowflake", "sun.max",
        "moon", "cloud", "cloud.rain", "bolt", "mountain.2", "water.waves", "camera.macro", "sun.horizon",
        "rainbow", "wind", "pawprint", "dog", "cat", "bird", "lizard", "tortoise", "hare", "ant", "ladybug",
        "cart", "bag", "basket", "gift", "creditcard", "banknote", "giftcard", "handbag", "tshirt", "shoe",
        "eyeglasses", "laptopcomputer", "desktopcomputer", "iphone", "phone", "wifi", "keyboard", "printer",
        "camera.aperture", "briefcase", "graduationcap", "pencil", "doc.text", "folder", "calendar", "clock",
        "alarm", "envelope", "paperplane", "studentdesk", "backpack", "cross.case", "pills", "stethoscope",
        "bandage", "heart.text.square", "brain.head.profile", "lungs", "person", "person.2", "person.3",
        "figure.2.and.child.holdinghands", "figure.and.child.holdinghands", "party.popper", "balloon",
        "balloon.2", "hammer", "wrench.and.screwdriver", "screwdriver", "paintbrush.pointed", "scissors",
        "lightbulb", "paperclip", "ruler", "leaf.circle", "camera.filters", "theatermask.and.paintbrush",
        "music.quarternote.3", "radio", "hifispeaker", "car.fill", "square.grid.3x3.fill", "figure.play",
    ]

    private let columns = [GridItem(.adaptive(minimum: 70), spacing: CuratrSpacing.medium)]

    var body: some View {
        VStack(spacing: 0) {
            CuratrModalHeader(title: "Choose Icon", onClose: { dismiss() })
            searchField
            divider
            if filteredOptions.isEmpty {
                emptyState
            } else {
                iconGrid
            }
        }
        .background(CuratrColor.background)
    }

    private var divider: some View {
        Rectangle()
            .fill(CuratrColor.border)
            .frame(height: 1)
    }

    private var searchField: some View {
        HStack(spacing: CuratrSpacing.small) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(CuratrColor.faint)
            TextField("Search icons...", text: $searchQuery)
                .curatrText(.body)
            if !searchQuery.isEmpty {
                Button {
                    searchQuery = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(CuratrColor.faint)
                }
                .buttonStyle(.curatr)
            }
        }
        .curatrFieldPill()
        .padding(.horizontal, CuratrSpacing.screenHorizontal)
        .padding(.vertical, CuratrSpacing.medium)
    }

    private var iconGrid: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: CuratrSpacing.medium) {
                ForEach(filteredOptions, id: \.self) { icon in
                    iconButton(for: icon)
                }
            }
            .padding(CuratrSpacing.screenHorizontal)
        }
        .curatrScrollEdgeLine()
    }

    private func iconButton(for icon: String) -> some View {
        let isSelected = selectedSymbolName == icon
        return Button {
            selection = .symbol(name: icon)
            dismiss()
        } label: {
            PrototypeListGlyph(
                name: icon, box: 48,
                card: ListColorPair(card: cardColor, font: fontColor).drawnCard,
                font: ListColorPair(card: cardColor, font: fontColor).drawnFont,
                place: .picker
            )
                .frame(width: 70, height: 70)
                .curatrShape(
                    .card,
                    fill: ListColorPair(card: cardColor, font: fontColor).drawnCard,
                    border: isSelected ? CuratrColor.text : CuratrColor.border,
                    weight: isSelected ? .selected : .regular,
                    elevation: .pressable
                )
        }
        .buttonStyle(.curatr)
    }

    /// The currently-selected symbol's name, or `nil` if nothing's selected yet or the current
    /// selection is a photo instead of a symbol.
    private var selectedSymbolName: String? {
        if case let .symbol(name) = selection { return name }
        return nil
    }

    private var emptyState: some View {
        VStack(spacing: CuratrSpacing.medium) {
            Spacer()
            Image(systemName: "magnifyingglass")
                .font(.system(size: 48))
                .foregroundStyle(CuratrColor.faint)
            Text("No icons found")
                .curatrText(.sectionTitle, color: CuratrColor.secondaryText)
            Spacer()
        }
    }

    private var filteredOptions: [String] {
        guard !searchQuery.isEmpty else { return Self.options }
        return Self.options.filter { $0.localizedCaseInsensitiveContains(searchQuery) }
    }
}
