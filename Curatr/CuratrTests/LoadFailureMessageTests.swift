import XCTest
@testable import Curatr

/// A screen's load is a `.task`, which SwiftUI cancels when the screen goes away mid-load — and the
/// cancelled request surfaces as the repository's ordinary `loadFailed`. That isn't a failure to
/// show: nobody asked for it to stop but the screen itself, and it loads again when it reappears.
final class LoadFailureMessageTests: XCTestCase {
    func testALoadThatFailsOnItsOwnShowsWhyItFailed() async {
        let message = await Task { SchemaRepositoryError.loadFailed.loadFailureMessage }.value

        XCTAssertEqual(message, "Couldn't load this List. Check your connection and try again.")
    }

    func testALoadCancelledBecauseItsScreenWentAwayShowsNothing() async {
        let load = Task { () -> String? in
            do {
                // Stands in for the request in flight when the screen goes away.
                try await Task.sleep(for: .seconds(60))
                return nil
            } catch {
                // What the repository throws for its cancelled request, already classified.
                return SchemaRepositoryError.loadFailed.loadFailureMessage
            }
        }
        load.cancel()

        let message = await load.value

        XCTAssertNil(message)
    }
}
