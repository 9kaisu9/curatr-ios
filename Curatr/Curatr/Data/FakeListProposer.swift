import Foundation

/// A `ListProposer` with no network: proposes a small List named after the first words of the
/// description, so the Simulator and UI tests can describe a List end to end. A description
/// containing "fail" fails, and one containing "limit" meets the day's limit.
actor FakeListProposer: ListProposer {
    private(set) var receivedDescriptions: [String] = []

    func propose(description: String) async throws -> ListProposal {
        receivedDescriptions.append(description)
        try? await Task.sleep(for: .milliseconds(300))
        if description.localizedCaseInsensitiveContains("limit") {
            throw ListProposerError.dailyLimitReached(limit: 10)
        }
        if description.localizedCaseInsensitiveContains("fail") {
            throw ListProposerError.failed
        }
        let name = description.split(separator: " ").prefix(3).joined(separator: " ").capitalized
        return ListProposal(
            name: name,
            symbol: "star",
            description: "Proposed from “\(description)”",
            ratingEnabled: true,
            placesEnabled: true,
            fields: [
                .init(name: "Kind", type: .singleSelect, options: ["Classic", "New", "Odd"]),
                .init(name: "Times visited", type: .number, lowerBound: 1, upperBound: 10),
                .init(name: "Notes", type: .text),
            ]
        )
    }
}
