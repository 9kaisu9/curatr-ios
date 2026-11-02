import SwiftUI

// PROTOTYPE — throwaway, never merge (branch kaisu/prototype-entry-field-headings, #243).
//
// Question: how should a Field's name read on the Entry screen, so it's a heading for its value
// without competing with the Entry's Name?
// A switcher at the foot of an Entry's screen flips the Fields between:
//   0 Today   — `label`: 12 bold grey, uppercase, tracked. The baseline.
//   1 Control — `control` 14 bold black, stacked over the value.
//   2 Row     — `rowTitle` 16 bold black: the value's size, told apart by weight.
//   3 Section — `sectionTitle` 18 bold black, with more room between Fields.
//   4 Side    — a spec sheet: the name in a left column, the value beside it.
//   5 Cards   — each Field its own bordered card.
// "div" adds dividers between Fields. "entry" flips between a long and a short sample Entry.
//
// Launched with -prototypeFieldHeadings, the app skips sign-in and opens the real Entry screen on
// the sample Entries. Inside the normal app the switcher shows on any Entry too.

enum FieldHeadingVariant: String, CaseIterable {
    case today, control, row, section, side, cards

    var label: String {
        switch self {
        case .today: "0 Today"
        case .control: "1 Control"
        case .row: "2 Row"
        case .section: "3 Section"
        case .side: "4 Side"
        case .cards: "5 Cards"
        }
    }

    static let storageKey = "prototype.fieldHeadingVariant"
    static let dividersKey = "prototype.fieldHeadingDividers"
    static let entryKey = "prototype.fieldHeadingEntry"
}

enum FieldHeadingSample: String, CaseIterable {
    case long, short
}

/// The Fields as the chosen variant draws them, in place of `EntryDetailView`'s own.
struct PrototypeEntryFields: View {
    let schema: SchemaDraft
    let entry: Entry
    let onOpenPhoto: (PhotoID) -> Void

    @AppStorage(FieldHeadingVariant.storageKey) private var variant: FieldHeadingVariant = .row
    @AppStorage(FieldHeadingVariant.dividersKey) private var dividers = false

    var body: some View {
        ForEach(Array(schema.fields.enumerated()), id: \.element.id) { index, field in
            VStack(alignment: .leading, spacing: 0) {
                if dividers, index > 0 {
                    Rectangle()
                        .fill(CuratrColor.faint)
                        .frame(height: 1)
                        .padding(.bottom, CuratrSpacing.large)
                }
                row(for: field)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, topPadding(index: index))
        }
    }

    private func topPadding(index: Int) -> CGFloat {
        switch variant {
        case .today: CuratrSpacing.small
        case .control, .row: dividers ? 0 : CuratrSpacing.small
        case .section: dividers ? 0 : CuratrSpacing.large
        case .side: 0
        case .cards: 0
        }
    }

    @ViewBuilder
    private func row(for field: FieldDraft) -> some View {
        switch variant {
        case .today:
            stacked(field, style: .label, spacing: CuratrSpacing.xs)
        case .control:
            stacked(field, style: .control, spacing: CuratrSpacing.xs)
        case .row:
            stacked(field, style: .rowTitle, spacing: CuratrSpacing.xs)
        case .section:
            stacked(field, style: .sectionTitle, spacing: CuratrSpacing.xs)
        case .side:
            side(field)
        case .cards:
            stacked(field, style: .control, spacing: CuratrSpacing.xs)
                .padding(CuratrSpacing.cardPadding)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(CuratrColor.surface, in: RoundedRectangle(cornerRadius: CuratrRadius.large))
                .overlay(RoundedRectangle(cornerRadius: CuratrRadius.large).stroke(CuratrColor.border))
        }
    }

    private func stacked(_ field: FieldDraft, style: CuratrTextStyle, spacing: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: spacing) {
            Text(field.displayName).curatrText(style)
            value(of: field)
        }
    }

    @ViewBuilder
    private func side(_ field: FieldDraft) -> some View {
        if entry.fieldValues[field.id]?.photoIDs != nil {
            stacked(field, style: .control, spacing: CuratrSpacing.small)
        } else {
            HStack(alignment: .firstTextBaseline, spacing: CuratrSpacing.medium) {
                Text(field.displayName)
                    .curatrText(.control)
                    .frame(width: 104, alignment: .leading)
                value(of: field)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    @ViewBuilder
    private func value(of field: FieldDraft) -> some View {
        if let photoIDs = entry.fieldValues[field.id]?.photoIDs {
            PhotoFieldValueRow(photoIDs: photoIDs, onOpen: onOpenPhoto)
        } else {
            Text(entry.fieldValues[field.id].flatMap { $0.displayText(in: field) } ?? "—")
                .curatrText(.body)
        }
    }
}

#if DEBUG
/// The floating switcher: ‹ variant › div entry — high-contrast and plainly not part of the design.
struct FieldHeadingsPrototypeSwitcher: View {
    @AppStorage(FieldHeadingVariant.storageKey) private var variant: FieldHeadingVariant = .row
    @AppStorage(FieldHeadingVariant.dividersKey) private var dividers = false
    @AppStorage(FieldHeadingVariant.entryKey) private var sample: FieldHeadingSample = .long

    var body: some View {
        HStack(spacing: CuratrSpacing.xs) {
            Button { variant = step(by: -1) } label: { Image(systemName: "chevron.left").frame(width: 32, height: 32) }
            Text(variant.label)
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .frame(minWidth: 84)
            Button { variant = step(by: 1) } label: { Image(systemName: "chevron.right").frame(width: 32, height: 32) }
            Divider().frame(height: 20).overlay(.yellow.opacity(0.4))
            pill("div:\(dividers ? "on" : "off")") { dividers.toggle() }
            pill(sample.rawValue) { sample = sample == .long ? .short : .long }
        }
        .foregroundStyle(.yellow)
        .padding(.horizontal, CuratrSpacing.small)
        .padding(.vertical, CuratrSpacing.xs)
        .background(Capsule().fill(.black))
        .shadow(color: .black.opacity(0.3), radius: 8, y: 2)
    }

    private func pill(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .padding(.horizontal, 6)
                .padding(.vertical, 4)
                .foregroundStyle(.black)
                .background(Capsule().fill(.yellow))
        }
    }

    private func step(by offset: Int) -> FieldHeadingVariant {
        let all = FieldHeadingVariant.allCases
        let index = all.firstIndex(of: variant)!
        return all[(index + offset + all.count) % all.count]
    }
}
#endif

/// The real Entry screen on the sample Entries, with no sign-in and no backend.
struct FieldHeadingsPrototypeRoot: View {
    @AppStorage(FieldHeadingVariant.entryKey) private var sample: FieldHeadingSample = .long
    @State private var store = FakePhotoStore()
    @State private var isSeeded = false

    /// -prototypeNoPhoto drops the Main Photo, so more Fields fit in one screenshot.
    private var hidesPhoto: Bool { ProcessInfo.processInfo.arguments.contains("-prototypeNoPhoto") }

    var body: some View {
        Group {
            if isSeeded {
                let current = sample == .long ? FieldHeadingsSamples.long : FieldHeadingsSamples.short
                NavigationStack {
                    EntryDetailView(
                        entry: hidesPhoto ? withoutMainPhoto(current.entry) : current.entry,
                        schema: current.schema,
                        entryRepository: nil,
                        listID: ListID(),
                        canEdit: false,
                        canReport: false
                    )
                }
                .id(sample)
                .environment(PhotoUploads(store: store))
                .environment(\.photoStore, store)
            } else {
                Color.clear
            }
        }
        .task {
            let jpeg = FieldHeadingsSamples.photoJPEG
            for photoID in FieldHeadingsSamples.allPhotoIDs {
                try? await store.upload(jpeg, for: photoID, as: .full)
                try? await store.upload(jpeg, for: photoID, as: .thumbnail)
            }
            isSeeded = true
        }
    }

    private func withoutMainPhoto(_ entry: Entry) -> Entry {
        var entry = entry
        entry.mainPhoto = nil
        return entry
    }
}

enum FieldHeadingsSamples {
    struct Sample {
        let entry: Entry
        let schema: SchemaDraft
    }

    private static let mainPhotoLong = PhotoID()
    private static let mainPhotoShort = PhotoID()
    private static let fieldPhotos = [PhotoID(), PhotoID(), PhotoID()]

    static var allPhotoIDs: [PhotoID] { [mainPhotoLong, mainPhotoShort] + fieldPhotos }

    /// A plain warm gradient standing in for a photo.
    static let photoJPEG: Data = {
        let size = CGSize(width: 900, height: 900)
        let image = UIGraphicsImageRenderer(size: size).image { context in
            let colors = [UIColor(red: 0.62, green: 0.36, blue: 0.20, alpha: 1).cgColor,
                          UIColor(red: 0.93, green: 0.74, blue: 0.48, alpha: 1).cgColor]
            let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: nil)!
            context.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: size.width, y: size.height), options: [])
        }
        return image.jpegData(compressionQuality: 0.8)!
    }()

    static let long: Sample = {
        let cuisine = FieldOptionDraft(name: "Italian")
        let dishes = ["Pici cacio e pepe", "Pappardelle with beef shin ragù", "Burrata", "Tiramisu"]
            .map { FieldOptionDraft(name: $0) }
        let fields = [
            FieldDraft(name: "Cuisine", type: .singleSelect, options: [cuisine], position: 0),
            FieldDraft(name: "What we ordered", type: .multiSelect, options: dishes, position: 1),
            FieldDraft(name: "Visited", type: .date, position: 2),
            FieldDraft(name: "Price per head", type: .number, position: 3),
            FieldDraft(name: "Would go back", type: .boolean, position: 4),
            FieldDraft(name: "Notes", type: .text, position: 5),
            FieldDraft(name: "Who recommended it", type: .text, position: 6),
            FieldDraft(name: "Photos", type: .photo, position: 7),
        ]
        let notes = "Queued for about forty minutes on a Tuesday, which was worth it. The pici was the "
            + "best thing on the table, and the sauce held together right to the end. Sit at the "
            + "counter if you can. Go early, because they don't take bookings and the good dishes "
            + "sell out by nine."
        let entry = Entry(
            id: EntryID(),
            name: "Padella",
            rating: 8.5,
            mainPhoto: mainPhotoLong,
            place: Place(latitude: 51.5054, longitude: -0.0910, name: "Padella", address: "6 Southwark St, London"),
            fieldValues: [
                fields[0].id: .singleSelect(cuisine.id),
                fields[1].id: .multiSelect(dishes.map(\.id)),
                fields[2].id: .date(Date(timeIntervalSince1970: 1_790_000_000)),
                fields[3].id: .number(28),
                fields[4].id: .boolean(true),
                fields[5].id: .text(notes),
                fields[7].id: .photo(fieldPhotos),
            ]
        )
        return Sample(entry: entry, schema: SchemaDraft(fields: fields, placesEnabled: true))
    }()

    static let short: Sample = {
        let drink = FieldOptionDraft(name: "Flat white")
        let fields = [
            FieldDraft(name: "Drink", type: .singleSelect, options: [drink], position: 0),
            FieldDraft(name: "Notes", type: .text, position: 1),
        ]
        let entry = Entry(
            id: EntryID(),
            name: "Monmouth",
            rating: 9,
            mainPhoto: mainPhotoShort,
            fieldValues: [fields[0].id: .singleSelect(drink.id), fields[1].id: .text("Strong and smooth.")]
        )
        return Sample(entry: entry, schema: SchemaDraft(fields: fields))
    }()
}
