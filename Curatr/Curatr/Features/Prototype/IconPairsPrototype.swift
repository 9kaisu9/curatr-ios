// PROTOTYPE — throwaway. Lives only on kaisu/prototype-icon-pairs, never main.
//
// Question: should a List get a second colour, picked only from colours that pair with its card,
// that colours its symbol icon and the Entry spec sheet's name cells? Which pairs should each card
// offer, and how strong should the name cells be?
//
// Launch with `-protoPairs YES`: a board for one card colour, a row per possible second colour (its
// icon on the card, then an Entry's spec sheet), switched by the bar at the bottom: card ◀ ▶, and a
// tap on the label cycles the strength. `-protoPairsExport <dir>` renders every board to PNGs there.
//
// Strengths:
//   pale  — name cells a pale tint of the second colour, chips the card's accent (as today)
//   full  — name cells the second colour itself, chips the card's accent
//   chips — name cells pale, chips the second colour itself
//   kai   — Kai's pick: every other colour offered; name cells and chips both the second colour itself,
//           with white drawn as an off-white so its name cells stand apart from the white values
//
// Rows marked "offered" are my proposed pairing table; "left out" rows are shown so it can be judged.

import SwiftUI

enum ProtoStrength: String, CaseIterable {
    case pale, full, chips, kai

    var label: String {
        switch self {
        case .pale: "Pale names"
        case .full: "Full names"
        case .chips: "Pale names, chips in it"
        case .kai: "Names and chips in it"
        }
    }
}

enum ProtoPairs {
    /// Proposed: which second colours each card offers. Close hues and low-contrast pairs left out.
    static let offered: [String: [String]] = [
        "white": ["black", "red", "orange", "yellow", "green", "teal", "blue", "purple", "pink"],
        "black": ["white", "red", "orange", "yellow", "green", "teal", "blue", "purple", "pink"],
        "red": ["white", "black", "yellow", "teal", "blue"],
        "orange": ["white", "black", "teal", "blue", "purple"],
        "yellow": ["black", "red", "blue", "purple", "pink"],
        "green": ["white", "black", "red", "purple", "pink"],
        "teal": ["white", "black", "red", "orange", "yellow", "purple", "pink"],
        "blue": ["white", "black", "orange", "yellow", "pink"],
        "purple": ["white", "black", "orange", "yellow", "green", "teal"],
        "pink": ["white", "black", "yellow", "green", "teal", "blue"],
    ]

    /// Kai's pick offers every colour but the card's own.
    static func isOffered(_ second: String, on card: String, _ strength: ProtoStrength) -> Bool {
        strength == .kai ? second != card : offered[card]?.contains(second) ?? false
    }

    /// The second colour as name cells and chips draw it: white as an off-white, apart from the
    /// sheet's white value cells.
    static func solid(_ color: ListColor) -> ListColor {
        color == .white ? ListColor(hex: "#EFEFEF")! : color
    }

    static func color(_ name: String) -> ListColor {
        ListColor.presets.first { $0.name == name }!.color
    }

    static func mixed(_ color: ListColor, toWhite amount: Double) -> ListColor {
        func channel(_ shift: UInt32) -> Int {
            let from = Double((color.value >> shift) & 0xFF)
            return Int((from + (255 - from) * amount).rounded())
        }
        return ListColor(hex: String(format: "%02X%02X%02X", channel(16), channel(8), channel(0)))!
    }

    static let schema: SchemaDraft = {
        var schema = SchemaDraft()
        func add(_ type: FieldType, _ name: String, _ options: [String] = []) {
            let id = schema.addField(type: type)
            var field = schema.field(id)!
            field.name = name
            field.options = options.map { FieldOptionDraft(name: $0) }
            schema.updateField(field)
        }
        add(.text, "Author")
        add(.singleSelect, "Genre", ["Fiction", "Essays"])
        add(.multiSelect, "Mood", ["Slow", "Funny"])
        add(.boolean, "Read Again")
        return schema
    }()

    static let entry: Entry = {
        let f = schema.fields
        return Entry(id: EntryID(), name: "The Remains of the Day", rating: 9, fieldValues: [
            f[0].id: .text("Kazuo Ishiguro"),
            f[1].id: .singleSelect(f[1].options[0].id),
            f[2].id: .multiSelect(f[2].options.map(\.id)),
            f[3].id: .boolean(true),
        ])
    }()
}

/// One possible second colour on one card: the icon, then an Entry's sheet.
private struct ProtoPairRow: View {
    let card: ListColor
    /// nil for today's automatic look.
    let second: String?
    let strength: ProtoStrength

    var body: some View {
        let palette = ListPalette(card: card)
        let secondColor = second.map(ProtoPairs.color)
        let isOffered = second.map { ProtoPairs.isOffered($0, on: cardName, strength) } ?? true
        let glyph = secondColor ?? palette.ink
        let tint: ListColor = switch (secondColor, strength) {
        case (nil, _): palette.tint
        case let (s?, .kai): ProtoPairs.solid(s)
        case let (s?, .full): s
        case let (s?, _): ProtoPairs.mixed(s, toWhite: 0.72)
        }
        let accent: ListColor = switch (secondColor, strength) {
        case let (s?, .chips): s
        case let (s?, .kai): ProtoPairs.solid(s)
        default: palette.accent
        }
        let page = CuratrPage(
            background: palette.card.color,
            text: palette.ink.color,
            secondaryText: palette.ink.color.opacity(palette.supportingInkOpacity),
            tint: tint.color,
            onTint: tint.ink.color,
            accent: accent.color,
            onAccent: accent.ink.color,
            statusBar: .ground
        )
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                if let image = ListSymbolSticker.image(
                    symbol: "book.fill", side: 76, scale: 2,
                    glyph: UIColor(glyph.color), card: UIColor(palette.card.color),
                    gapsGlyph: glyph.ink == .white
                ) {
                    Image(uiImage: image).frame(width: 76, height: 76)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(second.map { "+ \($0.capitalized)" } ?? "Automatic (today)")
                        .curatrText(.sectionTitle, color: palette.ink.color)
                    Text(isOffered ? "offered" : "left out")
                        .curatrText(.control, color: isOffered ? palette.ink.color : palette.ink.color.opacity(0.6))
                        .strikethrough(!isOffered)
                }
                Spacer()
            }
            EntrySpecSheet(entry: ProtoPairs.entry, schema: ProtoPairs.schema, showOnListMap: nil) { _ in }
                .environment(\.curatrPage, page)
        }
        .padding(16)
        .background(palette.card.color)
        .opacity(isOffered ? 1 : 0.55)
    }

    private var cardName: String {
        ListColor.presets.first { $0.color == card }?.name ?? ""
    }
}

struct ProtoPairsBoard: View {
    let cardName: String
    let strength: ProtoStrength

    var body: some View {
        let others = ListColor.presets.map(\.name).filter { $0 != cardName }
        let offered = others.filter { ProtoPairs.isOffered($0, on: cardName, strength) }
        VStack(spacing: 0) {
            Text("\(cardName.capitalized) card · \(strength.label)")
                .curatrText(.screenTitle)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(CuratrColor.background)
            ForEach([nil] + offered + others.filter { !offered.contains($0) }, id: \.self) { (second: String?) in
                ProtoPairRow(card: ProtoPairs.color(cardName), second: second, strength: strength)
                Rectangle().fill(Color.gray).frame(height: 6)
            }
        }
    }
}

/// Every card against every second colour: the icon on the card, and a pale and a full name-cell
/// swatch beneath it. Struck through where the proposed table leaves the pair out.
struct ProtoIconMatrix: View {
    var body: some View {
        let names = ListColor.presets.map(\.name)
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Text("card ↓  second →").font(.system(size: 11, weight: .bold)).frame(width: 84, alignment: .leading)
                ForEach(names, id: \.self) { Text($0).font(.system(size: 11, weight: .bold)).frame(width: 84) }
            }
            ForEach(names, id: \.self) { card in
                HStack(spacing: 4) {
                    Text(card).font(.system(size: 13, weight: .bold)).frame(width: 84, alignment: .leading)
                    ForEach(names, id: \.self) { second in
                        cell(card: card, second: second)
                    }
                }
            }
        }
        .padding(12)
        .background(Color(white: 0.85))
    }

    @ViewBuilder
    private func cell(card: String, second: String) -> some View {
        let cardColor = ProtoPairs.color(card)
        let secondColor = ProtoPairs.color(second)
        let offered = ProtoPairs.offered[card]?.contains(second) ?? false
        let glyph = card == second ? ListPalette(card: cardColor).ink : secondColor
        VStack(spacing: 4) {
            if let image = ListSymbolSticker.image(
                symbol: "book.fill", side: 52, scale: 2,
                glyph: UIColor(glyph.color), card: UIColor(cardColor.color), gapsGlyph: glyph.ink == .white
            ) {
                Image(uiImage: image).frame(width: 52, height: 52)
            }
            HStack(spacing: 0) {
                ProtoPairs.mixed(secondColor, toWhite: 0.72).color
                secondColor.color
            }
            .frame(width: 60, height: 14)
            .overlay(Rectangle().stroke(Color.black, lineWidth: 1.5))
        }
        .frame(width: 84, height: 84)
        .background(cardColor.color)
        .overlay {
            if card == second {
                Text("auto").font(.system(size: 11, weight: .bold)).foregroundStyle(ListPalette(card: cardColor).ink.color)
                    .offset(y: 34)
            } else if !offered {
                Path { p in p.move(to: CGPoint(x: 0, y: 84)); p.addLine(to: CGPoint(x: 84, y: 0)) }
                    .stroke(Color.black.opacity(0.7), lineWidth: 3)
            }
        }
        .opacity(offered || card == second ? 1 : 0.45)
    }
}

struct ProtoPairsRoot: View {
    @State private var cardIndex = 2
    @State private var strength = ProtoStrength.pale
    @State private var exported = ""

    private var cards: [String] { ListColor.presets.map(\.name) }

    var body: some View {
        ScrollView {
            ProtoPairsBoard(cardName: cards[cardIndex], strength: strength)
                .padding(.bottom, 90)
        }
        .background(CuratrColor.background)
        .overlay(alignment: .bottom) {
            HStack(spacing: 4) {
                arrow("chevron.left", -1)
                Button {
                    strength = ProtoStrength.allCases[(ProtoStrength.allCases.firstIndex(of: strength)! + 1) % ProtoStrength.allCases.count]
                } label: {
                    Text("\(cards[cardIndex]) · \(strength.rawValue)")
                        .font(.system(size: 14, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white)
                        .frame(minWidth: 170)
                }
                arrow("chevron.right", 1)
            }
            .padding(4)
            .background(Capsule().fill(Color(white: 0.12).opacity(0.92)))
            .padding(.bottom, 8)
        }
        .task { export() }
    }

    private func arrow(_ symbol: String, _ step: Int) -> some View {
        Button {
            cardIndex = (cardIndex + step + cards.count) % cards.count
        } label: {
            Image(systemName: symbol).font(.system(size: 15, weight: .bold)).foregroundStyle(.white).frame(width: 40, height: 40)
        }
    }

    @MainActor
    private func export() {
        guard let dir = UserDefaults.standard.string(forKey: "protoPairsExport") else { return }
        try? FileManager.default.createDirectory(atPath: dir, withIntermediateDirectories: true)
        for card in cards {
            for strength in ProtoStrength.allCases {
                let renderer = ImageRenderer(content: ProtoPairsBoard(cardName: card, strength: strength).frame(width: 402))
                renderer.scale = 2
                if let data = renderer.uiImage?.pngData() {
                    try? data.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(card)-\(strength.rawValue).png"))
                }
            }
        }
        let matrix = ImageRenderer(content: ProtoIconMatrix())
        matrix.scale = 2
        try? matrix.uiImage?.pngData()?.write(to: URL(fileURLWithPath: dir).appendingPathComponent("matrix.png"))
        try? Data().write(to: URL(fileURLWithPath: dir).appendingPathComponent("DONE"))
    }
}
