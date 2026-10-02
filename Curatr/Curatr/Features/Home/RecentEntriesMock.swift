import SwiftUI

/// Placeholder data for home's Recent Entries section — a visual mock-up only, not
/// read from any repository. Replace with real Entries once the Entry list exists (#84).
struct RecentEntryMock: Identifiable {
    let id = UUID()
    let name: String
    let listName: String
    /// Stand-in for the Entry's Main Photo until Photos exist (#86).
    let thumbnail: ListIcon
    let rating: Double?

    static let samples: [RecentEntryMock] = [
        RecentEntryMock(
            name: "Route 66 Steakhouse",
            listName: "Restaurants",
            thumbnail: .symbol(name: "fork.knife", iconColor: .white, backgroundColor: .orange),
            rating: 8.5
        ),
        RecentEntryMock(
            name: "The Remains of the Day",
            listName: "Books I've Read",
            thumbnail: .symbol(name: "book.closed", iconColor: .white, backgroundColor: .blue),
            rating: 9.0
        ),
        RecentEntryMock(
            name: "Kaffeebar Mitte",
            listName: "Coffee",
            thumbnail: .symbol(name: "cup.and.saucer", iconColor: .black, backgroundColor: .yellow),
            rating: nil
        ),
    ]
}

/// One row of the Recent Entries section: thumbnail, Name, which List it's in, and its Rating
/// when it has one.
struct RecentEntryRow: View {
    let entry: RecentEntryMock

    var body: some View {
        HStack(spacing: CuratrSpacing.medium) {
            ListIconView(icon: entry.thumbnail)
                .frame(width: 56, height: 56)
                .overlay(RoundedRectangle(cornerRadius: CuratrSpacing.cardPadding).stroke(CuratrColor.border, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: CuratrSpacing.cardPadding))
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.name)
                    .font(.muli(16, bold: true))
                    .foregroundStyle(CuratrColor.black)
                    .lineLimit(1)
                Text(entry.listName)
                    .font(.muli(13))
                    .foregroundStyle(CuratrColor.gray)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            if let rating = entry.rating {
                Text(rating.formatted(.number.precision(.fractionLength(1))))
                    .font(.muli(15, bold: true))
                    .foregroundStyle(CuratrColor.black)
                    .padding(.horizontal, CuratrSpacing.medium)
                    .frame(height: 32)
                    .background(CuratrColor.rating)
                    .curatrPillShape()
            }
        }
    }
}

/// Behind home's "Recent Entries ›": every recent Entry rather than the first few. Mock data
/// only, like the section it expands — #84 replaces both with real Entries.
struct RecentEntriesView: View {
    var body: some View {
        ScrollView {
            VStack(spacing: CuratrSpacing.medium) {
                ForEach(RecentEntryMock.samples) { entry in
                    RecentEntryRow(entry: entry)
                }
            }
            .padding(.horizontal, CuratrSpacing.screenHorizontal)
            .padding(.vertical, CuratrSpacing.large)
        }
        .background(CuratrColor.background)
        .navigationTitle("Recent Entries")
        .navigationBarTitleDisplayMode(.large)
    }
}
