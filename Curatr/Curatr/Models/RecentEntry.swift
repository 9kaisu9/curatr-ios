import Foundation

/// One of home's Recent Entries: an Entry the Account recently added or changed, and which of its
/// Lists it is in — so home can show the List alongside it and open the Entry against that List's
/// Schema.
struct RecentEntry: Identifiable, Hashable, Sendable {
    let listID: ListID
    let entry: Entry

    var id: EntryID { entry.id }
}
