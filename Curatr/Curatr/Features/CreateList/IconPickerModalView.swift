import SwiftUI

/// The full icon-picker sheet, mirroring the RN reference's `IconPicker` modal: a header with a
/// close button, a search field, and a grid of icon options. Curatr renders SF Symbols where the
/// RN app renders Ionicons — the icon set is a curated equivalent, not a literal port, since the
/// two platforms don't share a symbol library.
struct IconPickerModalView: View {
    @Binding var selectedIcon: String?

    @Environment(\.dismiss) private var dismiss
    @State private var searchQuery = ""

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
        "pawprint",
        "bookmark", "paintbrush", "hammer", "wrench.and.screwdriver", "key", "lightbulb",
    ]

    private let columns = [GridItem(.adaptive(minimum: 70), spacing: CuratrSpacing.medium)]

    var body: some View {
        VStack(spacing: 0) {
            header
            divider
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

    private var header: some View {
        HStack {
            Color.clear.frame(width: 40, height: 40)
            Spacer()
            Text("Choose Icon")
                .font(.muli(20, bold: true))
                .foregroundStyle(CuratrColor.black)
            Spacer()
            closeButton
        }
        .padding(.horizontal, CuratrSpacing.screenHorizontal)
        .padding(.top, CuratrSpacing.large)
        .padding(.bottom, CuratrSpacing.medium)
    }

    private var closeButton: some View {
        Button(action: { dismiss() }) {
            Image(systemName: "xmark")
                .foregroundStyle(CuratrColor.black)
                .frame(width: 40, height: 40)
                .background(CuratrColor.lightGray)
                .overlay(Circle().stroke(CuratrColor.border, lineWidth: 1))
                .clipShape(Circle())
        }
        .buttonStyle(.curatr)
    }

    private var searchField: some View {
        HStack(spacing: CuratrSpacing.small) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(CuratrColor.lightGray)
            TextField("Search icons...", text: $searchQuery)
                .font(.muli(14))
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
        .frame(height: 50)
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
        let isSelected = selectedIcon == icon
        return Button {
            selectedIcon = icon
            dismiss()
        } label: {
            Image(systemName: icon)
                .font(.system(size: 28))
                .foregroundStyle(CuratrColor.black)
                .frame(width: 70, height: 70)
                .background(isSelected ? CuratrColor.primary : CuratrColor.white)
                .overlay(
                    RoundedRectangle(cornerRadius: CuratrRadius.large)
                        .stroke(isSelected ? CuratrColor.primaryActive : CuratrColor.border, lineWidth: isSelected ? 2 : 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: CuratrRadius.large))
        }
        .buttonStyle(.curatr)
    }

    private var emptyState: some View {
        VStack(spacing: CuratrSpacing.medium) {
            Spacer()
            Image(systemName: "magnifyingglass")
                .font(.system(size: 48))
                .foregroundStyle(CuratrColor.lightGray)
            Text("No icons found")
                .font(.muli(20))
                .foregroundStyle(CuratrColor.gray)
            Spacer()
        }
    }

    private var filteredOptions: [String] {
        guard !searchQuery.isEmpty else { return Self.options }
        return Self.options.filter { $0.localizedCaseInsensitiveContains(searchQuery) }
    }
}
