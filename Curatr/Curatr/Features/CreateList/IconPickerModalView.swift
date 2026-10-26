import SwiftUI

/// The full icon-picker sheet, mirroring the RN reference's `IconPicker` modal: a header with a
/// close button, a search field, two color-swatch rows (icon, then background), and a grid of
/// icon options. Curatr renders SF Symbols where the RN app renders Ionicons — the icon set is a
/// curated equivalent, not a literal port, since the two platforms don't share a symbol library.
/// Tapping a swatch previews that color on every symbol below without committing anything;
/// tapping a symbol commits all three at once (the symbol plus whichever icon/background colors
/// were last selected) and closes the sheet — color is configuration for the symbol you're about
/// to pick, not a separate choice with its own commit.
struct IconPickerModalView: View {
    @Binding var selection: ListIcon?

    @Environment(\.dismiss) private var dismiss
    @State private var searchQuery = ""
    @State private var selectedIconColor: ListIconColor
    @State private var selectedBackgroundColor: ListIconColor

    init(selection: Binding<ListIcon?>) {
        self._selection = selection
        if case let .symbol(_, iconColor, backgroundColor) = selection.wrappedValue {
            self._selectedIconColor = State(initialValue: iconColor)
            self._selectedBackgroundColor = State(initialValue: backgroundColor)
        } else {
            self._selectedIconColor = State(initialValue: .defaultIconColor)
            self._selectedBackgroundColor = State(initialValue: .defaultBackgroundColor)
        }
    }

    /// A curated set of SF Symbols covering the same categories as the RN reference's
    /// `ICON_OPTIONS` (food, travel, entertainment, sports, home, nature, work, and so on) —
    /// not a 1:1 port, since Ionicons and SF Symbols aren't the same library.
    static let options: [String] = [
        "list.bullet", "fork.knife", "cup.and.saucer", "wineglass", "birthday.cake",
        "airplane", "car.fill", "bicycle", "fuelpump", "map", "location", "globe",
        "film", "tv", "gamecontroller", "headphones", "music.note", "theatermasks",
        "figure.run", "sportscourt", "trophy", "medal", "basketball", "football",
        "tennisball", "dumbbell",
        "house", "bed.double", "sofa", "lamp.desk",
        "book", "graduationcap", "pencil", "doc.text",
        "leaf", "flame", "drop", "snowflake", "sun.max", "moon", "cloud",
        "cart", "bag", "creditcard", "gift",
        "laptopcomputer", "desktopcomputer", "camera", "phone", "wifi",
        "heart", "star", "flag", "person.2",
        "briefcase", "building.2",
        "pawprint", "toilet", "square.grid.3x3.fill", "figure.pool.swim", "mountain.2", "dice",
        "takeoutbag.and.cup.and.straw", "sun.horizon", "figure.play", "building.columns",
        "bookmark", "paintbrush", "hammer", "wrench.and.screwdriver", "key", "lightbulb",
    ]

    private let columns = [GridItem(.adaptive(minimum: 70), spacing: CuratrSpacing.medium)]

    var body: some View {
        VStack(spacing: 0) {
            CuratrModalHeader(title: "Choose Icon", onClose: { dismiss() })
            searchField
            colorRow(title: "Icon Color", selection: $selectedIconColor)
            colorRow(title: "Background Color", selection: $selectedBackgroundColor)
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

    // MARK: Color

    private func colorRow(title: String, selection: Binding<ListIconColor>) -> some View {
        ListIconColorRow(title: title, selection: selection)
            .padding(.bottom, CuratrSpacing.medium)
    }

    private var searchField: some View {
        HStack(spacing: CuratrSpacing.small) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(CuratrColor.lightGray)
            TextField("Search icons...", text: $searchQuery)
                .curatrText(.body)
            if !searchQuery.isEmpty {
                Button {
                    searchQuery = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(CuratrColor.lightGray)
                }
                .buttonStyle(.curatr)
            }
        }
        .padding(.horizontal, CuratrSpacing.medium)
        .frame(minHeight: 50)
        .background(CuratrColor.white)
        .overlay(
            RoundedRectangle(cornerRadius: CuratrRadius.large)
                .stroke(CuratrColor.border, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: CuratrRadius.large))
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
    }

    private func iconButton(for icon: String) -> some View {
        let isSelected = selectedSymbolName == icon
        return Button {
            selection = .symbol(name: icon, iconColor: selectedIconColor, backgroundColor: selectedBackgroundColor)
            dismiss()
        } label: {
            Image(systemName: icon)
                .font(.system(size: 28))
                .foregroundStyle(selectedIconColor.color)
                .frame(width: 70, height: 70)
                .background(selectedBackgroundColor.color)
                .overlay(
                    RoundedRectangle(cornerRadius: CuratrRadius.large)
                        .stroke(isSelected ? CuratrColor.black : CuratrColor.border, lineWidth: isSelected ? 2 : 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: CuratrRadius.large))
        }
        .buttonStyle(.curatr)
    }

    /// The currently-selected symbol's name, or `nil` if nothing's selected yet or the current
    /// selection is a photo instead of a symbol.
    private var selectedSymbolName: String? {
        if case let .symbol(name, _, _) = selection { return name }
        return nil
    }

    private var emptyState: some View {
        VStack(spacing: CuratrSpacing.medium) {
            Spacer()
            Image(systemName: "magnifyingglass")
                .font(.system(size: 48))
                .foregroundStyle(CuratrColor.lightGray)
            Text("No icons found")
                .curatrText(.sectionTitle, color: CuratrColor.gray)
            Spacer()
        }
    }

    private var filteredOptions: [String] {
        guard !searchQuery.isEmpty else { return Self.options }
        return Self.options.filter { $0.localizedCaseInsensitiveContains(searchQuery) }
    }
}

/// A titled row of `ListIconColor` swatches, scrolling sideways once it outgrows the screen. The
/// icon sheet shows two (symbol, then background); a photo icon gets one, for its card.
struct ListIconColorRow: View {
    let title: String
    @Binding var selection: ListIconColor
    /// The space either side of the swatches, inside the scroll view so they scroll edge to edge.
    var horizontalInset: CGFloat = CuratrSpacing.screenHorizontal

    var body: some View {
        VStack(alignment: .leading, spacing: CuratrSpacing.xs) {
            Text(title)
                .curatrText(.label)
                .padding(.horizontal, horizontalInset)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: CuratrSpacing.small) {
                    ForEach(ListIconColor.allCases) { color in
                        swatch(for: color)
                    }
                }
                .padding(.horizontal, horizontalInset)
                // Centers the row when every swatch fits without scrolling — a plain HStack in
                // a ScrollView hugs the leading edge instead, leaving a lopsided gap on the
                // trailing side. Still scrolls normally once the row is wider than the screen.
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func swatch(for color: ListIconColor) -> some View {
        let isSelected = selection == color
        return Button {
            selection = color
        } label: {
            Circle()
                .fill(color.color)
                .frame(width: 32, height: 32)
                .overlay(Circle().stroke(CuratrColor.border, lineWidth: isSelected ? 2 : 1))
        }
        .buttonStyle(.curatr)
        .accessibilityLabel(color.rawValue.capitalized)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
