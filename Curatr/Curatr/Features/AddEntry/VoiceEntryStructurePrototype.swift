import SwiftUI

// PROTOTYPE — throwaway, never merge (branch kaisu/prototype-voice-entry-structure, #242).
//
// Question: what structure should the Voice Entry screen's checklist have, so each row shows a
// Field's name, its Field Type and what can be said?
// The purple bar at the foot flips between:
//   Look    — A Divided card, B A card per Field, C Open rows, D Two columns.
//   Type    — builder words (Dropdown, Multi), plain words (Pick one, Pick any), icon, or an icon
//             with the builder word.
//   Options — chips, chips capped at 8, or today's line of text.
//   Core    — Name, Rating and Place in the same rows as the Fields, or in their own group.
//   Hints   — what Text, Date and unbounded Number rows say: nothing, Date only, or every row.
//   Result  — whether the Type stays once a value is back.
//   State   — ready, recording, working, result. The record and stop buttons move through them too.
//   List    — a short List, or a long one with a 20-Option Field.
//   Theme   — light or dark.
//
// Launched with -prototypeVoiceEntry, the app skips sign-in and opens this screen. Its data is
// fake and nothing records. It copies the real screen's header, controls and result notes.

protocol ProtoChoice: RawRepresentable<String>, CaseIterable, Hashable {
    var label: String { get }
}

enum ProtoLook: String, ProtoChoice {
    case dividedCard, cards, openRows, twoColumns
    var label: String {
        switch self {
        case .dividedCard: "A Divided card"
        case .cards: "B Cards"
        case .openRows: "C Open rows"
        case .twoColumns: "D Two columns"
        }
    }
}

enum ProtoTypeDisplay: String, ProtoChoice {
    case builderWord, plainWord, icon, iconAndWord
    var label: String {
        switch self {
        case .builderWord: "Builder word"
        case .plainWord: "Plain word"
        case .icon: "Icon"
        case .iconAndWord: "Icon + word"
        }
    }
}

enum ProtoOptions: String, ProtoChoice {
    case chips, capped, line
    var label: String {
        switch self {
        case .chips: "All chips"
        case .capped: "Chips, capped"
        case .line: "Line of text"
        }
    }
}

enum ProtoCore: String, ProtoChoice {
    case sameRows, ownGroup
    var label: String { self == .sameRows ? "Same rows" : "Own group" }
}

enum ProtoHints: String, ProtoChoice {
    case none, dateOnly, every
    var label: String {
        switch self {
        case .none: "None"
        case .dateOnly: "Date only"
        case .every: "Every row"
        }
    }
}

enum ProtoResultType: String, ProtoChoice {
    case stays, goes
    var label: String { self == .stays ? "Type stays" : "Type goes" }
}

enum ProtoState: String, ProtoChoice {
    case ready, recording, working, result
    var label: String { rawValue.capitalized }
}

enum ProtoList: String, ProtoChoice {
    case short, long
    var label: String { self == .short ? "Short" : "Long" }
}

enum ProtoTheme: String, ProtoChoice {
    case light, dark
    var label: String { rawValue.capitalized }
}

private enum ProtoSay {
    case nothing
    case text(String)
    case options(lead: String, [String])
}

private struct ProtoRow: Identifiable {
    var id: String { name }
    let name: String
    var isRequired = false
    /// Name, Rating and Place have none: they aren't Fields.
    var type: FieldType?
    var say: ProtoSay = .nothing
    var value: String?
}

private extension FieldType {
    var plainWord: String {
        switch self {
        case .singleSelect: "Pick one"
        case .multiSelect: "Pick any"
        default: pillLabel
        }
    }

    var iconName: String {
        switch self {
        case .text: "textformat"
        case .number: "number"
        case .date: "calendar"
        case .boolean: "checkmark.circle"
        case .singleSelect: "list.bullet"
        case .multiSelect: "checklist"
        case .photo: "photo"
        }
    }
}

private enum ProtoSample {
    static func core(_ list: ProtoList) -> [ProtoRow] {
        switch list {
        case .short:
            [
                ProtoRow(name: "Name", isRequired: true, value: "Padella"),
                ProtoRow(name: "Rating", say: .text("0 to 10"), value: "8.5"),
                ProtoRow(name: "Place", say: .text("where it was"), value: "Padella, Borough"),
            ]
        case .long:
            [
                ProtoRow(name: "Name", isRequired: true, value: "Barolo Cannubi 2016"),
                ProtoRow(name: "Rating", isRequired: true, say: .text("0 to 10"), value: "9.0"),
                ProtoRow(name: "Place", say: .text("where it was")),
            ]
        }
    }

    static func fields(_ list: ProtoList) -> [ProtoRow] {
        switch list {
        case .short:
            [
                ProtoRow(name: "Cuisine", isRequired: true, type: .singleSelect,
                         say: .options(lead: "one of", ["Italian", "Thai", "Japanese", "Mexican", "Indian"]), value: "Italian"),
                ProtoRow(name: "Vibe", type: .multiSelect,
                         say: .options(lead: "any of", ["Cosy", "Loud", "Romantic"]), value: "Loud, Cosy"),
                ProtoRow(name: "Spice", type: .number, say: .text("1 to 5")),
                ProtoRow(name: "Price", type: .number, value: "32"),
                ProtoRow(name: "Visited", type: .date, value: "2 Nov 2026"),
                ProtoRow(name: "Notes", type: .text, value: "The pici cacio e pepe is the one to get."),
                ProtoRow(name: "Would return", type: .boolean, value: "Yes"),
            ]
        case .long:
            [
                ProtoRow(name: "Grape", isRequired: true, type: .singleSelect, say: .options(lead: "one of", [
                    "Nebbiolo", "Barbera", "Dolcetto", "Sangiovese", "Montepulciano", "Pinot Noir", "Gamay",
                    "Syrah", "Grenache", "Tempranillo", "Cabernet Sauvignon", "Merlot", "Malbec", "Zinfandel",
                    "Chardonnay", "Riesling", "Sauvignon Blanc", "Chenin Blanc", "Grüner Veltliner", "Albariño",
                ]), value: "Nebbiolo"),
                ProtoRow(name: "Tasting notes", type: .multiSelect, say: .options(lead: "any of", [
                    "Cherry", "Rose", "Tar", "Leather", "Plum", "Tobacco", "Earth", "Oak", "Citrus", "Mineral", "Honey", "Spice",
                ]), value: "Cherry, Tar, Rose"),
                ProtoRow(name: "Region", type: .text, value: "Piedmont"),
                ProtoRow(name: "Vintage", type: .number, say: .text("at least 1900"), value: "2016"),
                ProtoRow(name: "Price paid", type: .number),
                ProtoRow(name: "Opened on", type: .date, value: "1 Nov 2026"),
                ProtoRow(name: "Decanted first, and for how long it sat", type: .text),
                ProtoRow(name: "Would buy again", isRequired: true, type: .boolean, value: "Yes"),
                ProtoRow(name: "Body", type: .number, say: .text("1 to 5"), value: "5"),
                ProtoRow(name: "Tannin", type: .number, say: .text("1 to 5"), value: "4"),
                ProtoRow(name: "Paired with", type: .text),
            ]
        }
    }

    static func addAfter(_ list: ProtoList) -> [ProtoRow] {
        [ProtoRow(name: list == .short ? "Dish photos" : "Label photos", type: .photo)]
    }

    static func heard(_ list: ProtoList) -> String {
        list == .short
            ? "Padella in Borough, Italian, loud but cosy, about 32 quid yesterday, eight and a half. The pici cacio e pepe is the one to get, and I'd go back."
            : "Barolo Cannubi 2016, a nine, Nebbiolo from Piedmont, cherry and tar and rose. Opened it on Sunday, big body, tannin about a four, I'd buy it again."
    }
}

struct VoiceEntryStructurePrototypeRoot: View {
    @AppStorage("prototype.voice.look") private var look = ProtoLook.dividedCard
    @AppStorage("prototype.voice.type") private var typeDisplay = ProtoTypeDisplay.iconAndWord
    @AppStorage("prototype.voice.options") private var options = ProtoOptions.chips
    @AppStorage("prototype.voice.core") private var core = ProtoCore.sameRows
    @AppStorage("prototype.voice.hints") private var hints = ProtoHints.none
    @AppStorage("prototype.voice.resultType") private var resultType = ProtoResultType.stays
    @AppStorage("prototype.voice.state") private var state = ProtoState.ready
    @AppStorage("prototype.voice.list") private var list = ProtoList.short
    /// The app's own Appearance setting, which its root applies.
    @AppStorage(Appearance.storageKey) private var theme = ProtoTheme.light

    @State private var revealedCount = Int.max
    @State private var levels: [Double] = Array(repeating: 0.05, count: 40)
    @State private var seconds = 0

    private let meter = Timer.publish(every: 0.08, on: .main, in: .common).autoconnect()
    private let clock = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var isResult: Bool { state == .result }

    /// As the real screen does, a Place the result didn't get moves under "Add after".
    private var coreRows: [ProtoRow] {
        ProtoSample.core(list).filter { !(isResult && $0.name == "Place" && $0.value == nil) }
    }

    private var addAfterRows: [ProtoRow] {
        ProtoSample.core(list).filter { isResult && $0.name == "Place" && $0.value == nil } + ProtoSample.addAfter(list)
    }

    private var fieldRows: [ProtoRow] { ProtoSample.fields(list) }

    var body: some View {
        VStack(spacing: 0) {
            CuratrModalHeader(title: "Voice Entry", onClose: {})
            ScrollView {
                VStack(alignment: .leading, spacing: CuratrSpacing.large) {
                    checklist
                    if isResult { resultNotes }
                }
                .padding(.horizontal, CuratrSpacing.screenHorizontal)
                .padding(.vertical, look == .dividedCard || look == .cards ? CuratrSpacing.large : CuratrSpacing.section)
            }
            .curatrScrollEdgeLine()
            controls
                .frame(maxWidth: .infinity)
                .padding(.horizontal, CuratrSpacing.screenHorizontal)
                .padding(.top, CuratrSpacing.large)
                .padding(.bottom, CuratrSpacing.large)
                .overlay(alignment: .top) {
                    Rectangle().fill(CuratrColor.border).frame(height: 1)
                }
            switcher
        }
        .background(CuratrColor.background)
        .onChange(of: state) { _, new in
            if new == .result { revealTicks() }
            if new == .recording { seconds = 0 }
            if new == .working {
                Task {
                    try? await Task.sleep(for: .seconds(1.6))
                    if state == .working { state = .result }
                }
            }
        }
        .onReceive(meter) { _ in
            guard state == .recording else { return }
            levels = Array(levels.dropFirst()) + [Double.random(in: 0.05...0.9)]
        }
        .onReceive(clock) { _ in
            if state == .recording { seconds += 1 }
        }
    }

    private func revealTicks() {
        revealedCount = 0
        Task {
            for index in 0..<(coreRows.count + fieldRows.count) {
                try? await Task.sleep(for: .milliseconds(140))
                withAnimation(.snappy) { revealedCount = index + 1 }
            }
        }
    }

    // MARK: Checklist

    private var checklist: some View {
        let core = coreRows
        let fields = fieldRows
        return VStack(alignment: .leading, spacing: CuratrSpacing.large) {
            if self.core == .ownGroup {
                rowsContainer(core, firstIndex: 0)
                rowsContainer(fields, firstIndex: core.count)
            } else {
                rowsContainer(core + fields, firstIndex: 0)
            }
            Text("Add after")
                .curatrText(.caption)
                .padding(.top, CuratrSpacing.small)
            rowsContainer(addAfterRows, firstIndex: Int.max / 2, isAddAfter: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .opacity(state == .working ? 0.4 : 1)
        .animation(.easeInOut, value: state == .working)
    }

    @ViewBuilder
    private func rowsContainer(_ rows: [ProtoRow], firstIndex: Int, isAddAfter: Bool = false) -> some View {
        let items = Array(rows.enumerated())
        switch look {
        case .dividedCard:
            CuratrCard {
                VStack(alignment: .leading, spacing: CuratrSpacing.medium) {
                    ForEach(items, id: \.element.id) { offset, row in
                        if offset > 0 { divider }
                        rowView(row, index: firstIndex + offset, isAddAfter: isAddAfter)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        case .cards:
            VStack(alignment: .leading, spacing: CuratrSpacing.small) {
                ForEach(items, id: \.element.id) { offset, row in
                    CuratrCard {
                        rowView(row, index: firstIndex + offset, isAddAfter: isAddAfter)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        case .openRows:
            VStack(alignment: .leading, spacing: CuratrSpacing.large) {
                ForEach(items, id: \.element.id) { offset, row in
                    rowView(row, index: firstIndex + offset, isAddAfter: isAddAfter)
                }
            }
        case .twoColumns:
            VStack(alignment: .leading, spacing: CuratrSpacing.medium) {
                ForEach(items, id: \.element.id) { offset, row in
                    if offset > 0 { divider }
                    rowView(row, index: firstIndex + offset, isAddAfter: isAddAfter)
                }
            }
        }
    }

    private var divider: some View {
        Rectangle().fill(CuratrColor.faint).frame(height: 1)
    }

    @ViewBuilder
    private func rowView(_ row: ProtoRow, index: Int, isAddAfter: Bool) -> some View {
        let showsTick = isResult && !isAddAfter
        let value = showsTick && index < revealedCount ? row.value : nil
        let type = (value != nil && resultType == .goes) ? nil : row.type
        HStack(alignment: .firstTextBaseline, spacing: CuratrSpacing.small) {
            if showsTick {
                Image(systemName: value == nil ? "circle" : "checkmark.circle.fill")
                    .foregroundStyle(value == nil ? CuratrColor.secondaryText : CuratrColor.text)
                    .contentTransition(.symbolEffect(.replace))
            }
            switch look {
            case .twoColumns:
                HStack(alignment: .top, spacing: CuratrSpacing.medium) {
                    VStack(alignment: .leading, spacing: CuratrSpacing.xs) {
                        FieldLabel(text: row.name, isRequired: row.isRequired)
                        typeView(type)
                    }
                    .frame(width: 112, alignment: .leading)
                    detail(row, value: value)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            case .openRows:
                VStack(alignment: .leading, spacing: CuratrSpacing.xs) {
                    HStack(alignment: .firstTextBaseline, spacing: CuratrSpacing.small) {
                        FieldLabel(text: row.name, isRequired: row.isRequired)
                        typeView(type)
                    }
                    detail(row, value: value)
                }
            case .dividedCard, .cards:
                VStack(alignment: .leading, spacing: CuratrSpacing.xs) {
                    HStack(alignment: .firstTextBaseline, spacing: CuratrSpacing.small) {
                        FieldLabel(text: row.name, isRequired: row.isRequired)
                        Spacer(minLength: CuratrSpacing.small)
                        typeView(type)
                    }
                    detail(row, value: value)
                }
            }
        }
    }

    @ViewBuilder
    private func typeView(_ type: FieldType?) -> some View {
        if let type {
            switch typeDisplay {
            case .builderWord:
                Text(type.pillLabel).curatrText(.caption)
            case .plainWord:
                Text(type.plainWord).curatrText(.caption)
            case .icon:
                Image(systemName: type.iconName)
                    .font(.caption)
                    .foregroundStyle(CuratrColor.secondaryText)
            case .iconAndWord:
                HStack(spacing: CuratrSpacing.xs) {
                    Image(systemName: type.iconName).font(.caption2)
                    Text(type.pillLabel).curatrFont(.caption)
                }
                .foregroundStyle(CuratrColor.secondaryText)
            }
        }
    }

    @ViewBuilder
    private func detail(_ row: ProtoRow, value: String?) -> some View {
        if let value {
            Text(value).curatrText(.body)
        } else {
            switch row.say {
            case let .options(lead, names):
                switch options {
                case .chips:
                    ProtoChips(names: names, cap: nil)
                case .capped:
                    ProtoChips(names: names, cap: 8)
                case .line:
                    Text("\(lead) \(names.joined(separator: ", "))").curatrText(.secondary)
                }
            case let .text(text):
                Text(text).curatrText(.secondary)
            case .nothing:
                if let hint = bareHint(row.type) {
                    Text(hint).curatrText(.secondary)
                }
            }
        }
    }

    /// A Boolean's "Yes/No" hint is here too, shown only when the Type alone doesn't already say it.
    private func bareHint(_ type: FieldType?) -> String? {
        if type == .boolean, typeDisplay == .icon { return "Yes/No" }
        switch (hints, type) {
        case (.none, _): return nil
        case (_, .date): return "\u{201C}yesterday\u{201D} works"
        case (.every, .text): return "say it in your own words"
        case (.every, .number): return "any number"
        default: return nil
        }
    }

    private var resultNotes: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.medium) {
            Text("Names may come out wrong — worth a check.")
                .curatrText(.secondary)
            DisclosureGroup {
                Text(ProtoSample.heard(list))
                    .curatrText(.body)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, CuratrSpacing.small)
            } label: {
                Text("What I heard")
                    .curatrText(.control)
            }
            .tint(CuratrColor.text)
        }
    }

    // MARK: Controls

    @ViewBuilder
    private var controls: some View {
        switch state {
        case .ready:
            VStack(spacing: CuratrSpacing.medium) {
                RoundRecordButton(systemName: "mic.fill", accessibilityLabel: "Start recording") { state = .recording }
                Text("12 Voice Entries left this month")
                    .curatrText(.caption)
            }
        case .recording:
            VStack(spacing: CuratrSpacing.medium) {
                VoiceLevelBars(levels: levels)
                    .frame(height: 48)
                Text(String(format: "%d:%02d", seconds / 60, seconds % 60))
                    .curatrText(.control)
                    .monospacedDigit()
                RoundRecordButton(systemName: "stop.fill", accessibilityLabel: "Stop recording") { state = .working }
            }
        case .working:
            VStack(spacing: CuratrSpacing.medium) {
                ProgressView()
                Text("Filling in the Entry…")
                    .curatrText(.secondary)
            }
            .frame(minHeight: 120)
        case .result:
            VStack(spacing: CuratrSpacing.medium) {
                CuratrPillButton(title: "Continue", fillWidth: true) { state = .ready }
                CuratrPillButton(title: "Add more · 11 left", filled: false, fillWidth: true) { state = .recording }
            }
        }
    }

    // MARK: Switcher

    /// Deliberately unlike the design being judged: a purple strip that isn't part of the screen.
    private var switcher: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: CuratrSpacing.xs) {
                menu("Look", $look)
                menu("Type", $typeDisplay)
                menu("Options", $options)
                menu("Core", $core)
                menu("Hints", $hints)
                menu("Result", $resultType)
                menu("State", $state)
                menu("List", $list)
                menu("Theme", $theme)
            }
            .padding(.horizontal, CuratrSpacing.small)
            .padding(.vertical, CuratrSpacing.xs)
        }
        .background(Color.purple)
    }

    private func menu<Choice: ProtoChoice>(_ title: String, _ selection: Binding<Choice>) -> some View {
        Menu {
            ForEach(Array(Choice.allCases), id: \.self) { choice in
                Button(choice.label) { selection.wrappedValue = choice }
            }
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.system(size: 9))
                Text(selection.wrappedValue.label).font(.system(size: 13, weight: .semibold))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, CuratrSpacing.small)
            .padding(.vertical, CuratrSpacing.xs)
            .background(Color.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 8))
        }
    }
}

/// An Option can't be tapped here, so these are filled with no border, unlike the builder's chips.
private struct ProtoChips: View {
    let names: [String]
    let cap: Int?

    @State private var isExpanded = false

    private var shown: [String] {
        guard let cap, !isExpanded else { return names }
        return Array(names.prefix(cap))
    }

    var body: some View {
        ChipFlowLayout(spacing: CuratrSpacing.xs) {
            ForEach(shown, id: \.self) { name in
                chip(name, color: CuratrColor.text)
            }
            if shown.count < names.count {
                Button {
                    isExpanded = true
                } label: {
                    chip("+\(names.count - shown.count) more", color: CuratrColor.secondaryText)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, CuratrSpacing.xs)
    }

    private func chip(_ name: String, color: Color) -> some View {
        Text(name)
            .curatrText(.secondary, color: color)
            .padding(.horizontal, CuratrSpacing.small)
            .padding(.vertical, CuratrSpacing.xs)
            .background(CuratrColor.tintedSurface, in: Capsule())
    }
}
