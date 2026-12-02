// PROTOTYPE — throwaway. Lives only on kaisu/prototype-entry-neobrutalist, never main.
//
// Question: how could the Entry screen's content area (the Fields and the map, below the header)
// look more Neobrutalist? Five variants of that area, on the real Entry screen, switched by the
// floating bar at the bottom (DEBUG only) or the `-protoEntryVariant <key>` launch argument:
//
//   current — what ships today: name over value, a faint 1pt line between
//   sheet   — one bordered spec sheet: a label column and a value column, 2pt rules between rows
//   cards   — a card per Field, its name a yellow sticker tab straddling the card's top border
//   bento   — value-first tiles in two columns, short values huge on coloured fills
//   poster  — no boxes: numbered sections under thick black rules, names inverted in black

import MapKit
import SwiftUI

enum EntryContentVariant: String, CaseIterable {
    case current, sheet, cards, bento, poster

    var label: String {
        switch self {
        case .current: "Current"
        case .sheet: "Spec sheet"
        case .cards: "Sticker cards"
        case .bento: "Bento tiles"
        case .poster: "Poster"
        }
    }
}

/// What every variant draws from: the Fields in the Schema's order, with the Entry's value for each.
struct EntryContentProto: View {
    let variant: EntryContentVariant
    let entry: Entry
    let schema: SchemaDraft
    let place: Place?
    let showOnListMap: (() -> Void)?
    let onOpenPhoto: (PhotoID) -> Void
    /// Today's content, as `EntryDetailView` draws it.
    let current: AnyView

    var body: some View {
        switch variant {
        case .current: current
        case .sheet: SheetVariant(model: model)
        case .cards: CardsVariant(model: model)
        case .bento: BentoVariant(model: model)
        case .poster: PosterVariant(model: model)
        }
    }

    private var model: ProtoModel {
        ProtoModel(
            rows: schema.fields.map { ProtoRow(field: $0, value: entry.fieldValues[$0.id]) },
            place: place, showOnListMap: showOnListMap, onOpenPhoto: onOpenPhoto
        )
    }
}

struct ProtoRow: Identifiable {
    let field: FieldDraft
    let value: FieldValue?
    var id: UUID { field.id }

    /// Fits half a row: a number, a date, yes/no, one option, or a few words.
    var isShort: Bool {
        switch value {
        case .number, .date, .boolean, .singleSelect: true
        case let .text(text): text.count <= 16
        case nil: true
        default: false
        }
    }

    var optionNames: [String] {
        switch value {
        case let .singleSelect(id): field.options.filter { $0.id == id }.map(\.name)
        case let .multiSelect(ids): ids.compactMap { id in field.options.first { $0.id == id }?.name }
        default: []
        }
    }
}

struct ProtoModel {
    let rows: [ProtoRow]
    let place: Place?
    let showOnListMap: (() -> Void)?
    let onOpenPhoto: (PhotoID) -> Void
}

// MARK: Shared bits

private struct ProtoChip: View {
    let name: String
    var fill = ListColor(hex: "#74B9FF")!

    var body: some View {
        Text(name)
            .curatrText(.control, color: fill.protoInk.color)
            .padding(.horizontal, 10)
            .frame(minHeight: 30)
            .curatrShape(.pill, fill: fill.color)
    }
}

/// A value with its own shape per type: options as chips, yes/no as a block, Photos as tiles.
private struct ProtoValue: View {
    let row: ProtoRow
    var style: CuratrTextStyle = .body
    var accent = ListColor(hex: "#74B9FF")!
    let onOpenPhoto: (PhotoID) -> Void

    var body: some View {
        switch row.value {
        case nil:
            Text("—").curatrText(style, color: CuratrColor.secondaryText)
        case let .photo(ids):
            PhotoFieldValueRow(photoIDs: ids, onOpen: onOpenPhoto)
        case .singleSelect, .multiSelect:
            ChipFlowLayout { ForEach(row.optionNames, id: \.self) { ProtoChip(name: $0, fill: accent) } }
        case let .boolean(yes):
            Text(yes ? "Yes" : "No")
                .curatrText(.button, color: yes ? accent.protoInk.color : .black)
                .padding(.horizontal, CuratrSpacing.medium)
                .frame(minHeight: 32)
                .curatrShape(.pill, fill: yes ? accent.color : CuratrColor.surface)
        case let value?:
            Text(value.displayText(in: row.field) ?? "—")
                .curatrText(style)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// The Place's map, flat and bordered, filling whatever box it's given.
private struct ProtoMap: View {
    let place: Place
    var height: CGFloat = 180

    var body: some View {
        Map(initialPosition: .region(MKCoordinateRegion(center: place.coordinate, latitudinalMeters: 600, longitudinalMeters: 600)), interactionModes: []) {
            Marker(place.title, coordinate: place.coordinate)
        }
        .frame(height: height)
        .allowsHitTesting(false)
    }
}

// MARK: B — Spec sheet

/// One bordered sheet: a yellow label column, a value column, 2pt black rules between rows, and the
/// map as the sheet's last row.
private struct SheetVariant: View {
    let model: ProtoModel
    @Environment(\.curatrPage) private var page

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(model.rows.enumerated()), id: \.element.id) { index, row in
                if index > 0 { rule }
                HStack(alignment: .top, spacing: 0) {
                    Text(row.field.displayName)
                        .curatrText(.control, color: page.tint.protoInk.color)
                        .frame(width: 92, alignment: .leading)
                        .padding(CuratrSpacing.medium)
                        .frame(maxHeight: .infinity, alignment: .topLeading)
                        .background(page.tint.color)
                    Rectangle().fill(CuratrColor.border).frame(width: 2)
                    ProtoValue(row: row, accent: page.accent, onOpenPhoto: model.onOpenPhoto)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(CuratrSpacing.medium)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            if let place = model.place {
                rule
                ProtoMap(place: place, height: 160)
            }
        }
        .background(CuratrColor.surface)
        .curatrShape(.card)
        .padding(.top, CuratrSpacing.small)
    }

    private var rule: some View {
        Rectangle().fill(CuratrColor.border).frame(height: 2)
    }
}

// MARK: C — Sticker cards

/// A white card per Field, its name a yellow sticker tab sat across the card's top border, its
/// value set a size up.
private struct CardsVariant: View {
    let model: ProtoModel

    var body: some View {
        VStack(alignment: .leading, spacing: 28) {
            ForEach(model.rows) { row in
                card(title: row.field.displayName) {
                    ProtoValue(row: row, style: row.isShort ? .sectionTitle : .body, onOpenPhoto: model.onOpenPhoto)
                }
            }
            if let place = model.place {
                card(title: "Where", padded: false) { ProtoMap(place: place, height: 160) }
            }
        }
        .padding(.top, CuratrSpacing.large)
    }

    private func card(title: String, padded: Bool = true, @ViewBuilder content: () -> some View) -> some View {
        content()
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, padded ? CuratrSpacing.large + 4 : 0)
            .padding(.horizontal, padded ? CuratrSpacing.cardPadding : 0)
            .padding(.bottom, padded ? CuratrSpacing.cardPadding : 0)
            .background(CuratrColor.surface)
            .curatrShape(.card)
            .overlay(alignment: .topLeading) {
                Text(title)
                    .curatrText(.control, color: CuratrColor.text)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .curatrShape(.pill, fill: CuratrColor.mainAction)
                    .offset(x: CuratrSpacing.medium, y: -15)
            }
    }
}

// MARK: D — Bento tiles

/// Value-first: short values huge on coloured tiles, two to a row; long ones full width on white.
private struct BentoVariant: View {
    let model: ProtoModel
    private let fills = [CuratrColor.mainAction, CuratrColor.selected, CuratrColor.rating, CuratrColor.surface]

    var body: some View {
        VStack(spacing: CuratrSpacing.medium) {
            ForEach(Array(groups.enumerated()), id: \.offset) { groupIndex, group in
                HStack(alignment: .top, spacing: CuratrSpacing.medium) {
                    ForEach(Array(group.enumerated()), id: \.element.id) { index, row in
                        tile(row, fill: row.isShort ? fills[(groupIndex * 2 + index) % fills.count] : CuratrColor.surface)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            if let place = model.place {
                VStack(alignment: .leading, spacing: 0) {
                    ProtoMap(place: place, height: 170)
                    Rectangle().fill(CuratrColor.border).frame(height: 2)
                    Text(place.title)
                        .curatrText(.rowTitle)
                        .padding(CuratrSpacing.medium)
                }
                .background(CuratrColor.surface)
                .curatrShape(.card)
            }
        }
        .padding(.top, CuratrSpacing.small)
    }

    /// Consecutive short rows paired; a long one, or a short one left alone, takes the whole row.
    private var groups: [[ProtoRow]] {
        var groups: [[ProtoRow]] = []
        var pending: ProtoRow?
        for row in model.rows {
            if row.isShort {
                if let first = pending { groups.append([first, row]); pending = nil } else { pending = row }
            } else {
                if let first = pending { groups.append([first]); pending = nil }
                groups.append([row])
            }
        }
        if let pending { groups.append([pending]) }
        return groups
    }

    private func tile(_ row: ProtoRow, fill: Color) -> some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.small) {
            Text(row.field.displayName)
                .curatrText(.control, color: CuratrColor.text)
            Spacer(minLength: 0)
            if row.isShort, row.value?.photoIDs == nil, row.optionNames.isEmpty {
                Text(row.value.flatMap { $0.displayText(in: row.field) } ?? "—")
                    .curatrText(.heroTitle, color: CuratrColor.text)
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
            } else if row.isShort {
                Text(row.optionNames.first ?? "—")
                    .curatrText(.heroTitle, color: CuratrColor.text)
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
            } else {
                ProtoValue(row: row, onOpenPhoto: model.onOpenPhoto)
            }
        }
        .frame(maxWidth: .infinity, minHeight: row.isShort ? 104 : nil, alignment: .topLeading)
        .padding(CuratrSpacing.cardPadding)
        .background(fill)
        .curatrShape(.card)
    }
}

// MARK: E — Poster

/// No boxes at all: each Field a numbered section under a thick black rule, its name inverted in
/// black, its value large and plain — type and rules doing the work cards do elsewhere.
private struct PosterVariant: View {
    let model: ProtoModel

    var body: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.section - 4) {
            ForEach(Array(model.rows.enumerated()), id: \.element.id) { index, row in
                section(number: index + 1, title: row.field.displayName) {
                    ProtoValue(row: row, style: row.isShort ? .screenTitle : .body, onOpenPhoto: model.onOpenPhoto)
                }
            }
            if let place = model.place {
                section(number: model.rows.count + 1, title: "Where") {
                    ProtoMap(place: place, height: 180)
                        .overlay { Rectangle().stroke(CuratrColor.border, lineWidth: 4) }
                }
            }
        }
        .padding(.top, CuratrSpacing.small)
    }

    private func section(number: Int, title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.medium) {
            Rectangle().fill(CuratrColor.border).frame(height: 4)
            HStack(spacing: CuratrSpacing.small) {
                Text(String(format: "%02d", number))
                    .curatrText(.control, color: CuratrColor.text)
                Text(title)
                    .curatrText(.control, color: .white)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.black)
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: Switcher

#if DEBUG
/// The prototype's own bar, deliberately unlike the design under review: a black capsule.
struct EntryContentVariantSwitcher: View {
    @Binding var variant: EntryContentVariant

    var body: some View {
        HStack(spacing: 4) {
            arrow("chevron.left", step: -1)
            Text("\(index + 1)/\(all.count) · \(variant.label)")
                .font(.system(size: 14, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white)
                .frame(minWidth: 170)
            arrow("chevron.right", step: 1)
        }
        .padding(4)
        .background(Capsule().fill(Color(white: 0.12).opacity(0.92)))
        .padding(.bottom, 8)
    }

    private var all: [EntryContentVariant] { EntryContentVariant.allCases }
    private var index: Int { all.firstIndex(of: variant) ?? 0 }

    private func arrow(_ symbol: String, step: Int) -> some View {
        Button {
            variant = all[(index + step + all.count) % all.count]
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 40, height: 40)
        }
        .accessibilityIdentifier(step < 0 ? "ProtoPrevVariant" : "ProtoNextVariant")
    }
}
#endif
