import XCTest

// PROTOTYPE (#283): screenshots of every palette on a List's screen and its Entry's. Never main.
final class ProtoPaletteTour: XCTestCase {
    func testTour() {
        continueAfterFailure = true
        for scheme in ["current", "tonal", "clash", "pale"] {
            let app = CuratrUITour.launchSignedIn(arguments: ["-protoPalette", scheme])
            app.buttons["Lists"].firstMatch.tap()
            CuratrUITour.screenshot("\(scheme)-home")
            for name in ["Red", "Orange", "Yellow", "Green", "Teal", "Blue", "Purple", "Pink", "Black", "Navy hex", "Mint hex", "Default"] {
                let card = app.listCard(name)
                for _ in 0..<6 where !card.isHittable || card.frame.maxY > 760 { app.swipeUp(velocity: .slow) }
                for _ in 0..<6 where !card.isHittable { app.swipeDown() }
                card.tap()
                let row = app.buttons.containing(.staticText, identifier: "Kaffeine \(name)").firstMatch
                guard row.waitForExistence(timeout: 5) else { XCTFail("no \(scheme) \(name)"); app.swipeBack(); continue }
                CuratrUITour.screenshot("\(scheme)-\(name)-list")
                row.tap()
                XCTAssertTrue(app.staticTexts["Good For"].waitForExistence(timeout: 5))
                let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72))
                start.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.44)), withVelocity: .slow, thenHoldForDuration: 0.3)
                CuratrUITour.screenshot("\(scheme)-\(name)-entry")
                app.swipeBack(); Thread.sleep(forTimeInterval: 0.6)
                app.swipeBack(); Thread.sleep(forTimeInterval: 0.6)
                for _ in 0..<2 { app.swipeDown(velocity: .fast) }
            }
            app.terminate()
        }
    }
}
