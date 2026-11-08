import XCTest
@testable import Curatr

/// The device's choice of theme (#251): what's stored, what's being previewed, and the last known
/// answer for each Account on whether it has Curatr Pro.
@MainActor
final class ThemeStoreTests: XCTestCase {
    private var defaults: UserDefaults!
    private let subscriber = AccountID(rawValue: UUID())
    private let other = AccountID(rawValue: UUID())

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: "ThemeStoreTests-\(UUID())")
    }

    private func store() -> ThemeStore { ThemeStore(defaults: defaults) }
    private func choice(_ id: String) -> ThemeChoice { ThemeChoice.withID(id)! }

    func testAFreshDeviceFollowsTheSystem() {
        XCTAssertEqual(store().drawn(for: nil).id, "system")
    }

    /// What `Appearance` stored before themes carries over.
    func testAnExistingDevicesChoiceCarriesOver() {
        defaults.set("dark", forKey: "appearance")
        XCTAssertEqual(store().drawn(for: nil).id, "dark")
        XCTAssertEqual(store().drawn(for: subscriber).id, "dark")
    }

    func testAFreeChoiceTakesEffectAndIsKept() {
        let themes = store()
        themes.choose(choice("light"), for: nil)
        XCTAssertEqual(themes.drawn(for: nil).id, "light")
        XCTAssertEqual(store().drawn(for: nil).id, "light")
    }

    /// Without Curatr Pro a paid theme is a preview: drawn everywhere, never stored.
    func testWithoutCuratrProAPaidThemeIsOnlyAPreview() {
        let themes = store()
        themes.choose(choice("dark"), for: other)
        themes.choose(choice("flat"), for: other)
        XCTAssertEqual(themes.drawn(for: other).id, "flat")
        XCTAssertEqual(themes.previewing?.id, "flat")
        // Relaunching is a new store.
        XCTAssertEqual(store().drawn(for: other).id, "dark")
    }

    func testLeavingThePickerEndsAPreview() {
        let themes = store()
        themes.choose(choice("light"), for: nil)
        themes.choose(choice("smooth"), for: nil)
        themes.endPreview()
        XCTAssertNil(themes.previewing)
        XCTAssertEqual(themes.drawn(for: nil).id, "light")
    }

    /// A free choice ends a preview too.
    func testAFreeChoiceEndsAPreview() {
        let themes = store()
        themes.choose(choice("smooth"), for: nil)
        themes.choose(choice("dark"), for: nil)
        XCTAssertNil(themes.previewing)
        XCTAssertEqual(themes.drawn(for: nil).id, "dark")
    }

    /// With Curatr Pro there's no Keep step: a tap applies and keeps it.
    func testWithCuratrProAPaidThemeIsKeptAtOnce() {
        let themes = store()
        themes.record(hasCuratrPro: true, for: subscriber)
        themes.choose(choice("brutalist"), for: subscriber)
        XCTAssertNil(themes.previewing)
        XCTAssertEqual(themes.drawn(for: subscriber).id, "brutalist")
        XCTAssertEqual(store().drawn(for: subscriber).id, "brutalist")
    }

    /// Subscribing from Keep stores what was being previewed.
    func testKeepingAPreviewOnceSubscribedStoresIt() {
        let themes = store()
        themes.choose(choice("flat"), for: subscriber)
        themes.record(hasCuratrPro: true, for: subscriber)
        themes.keepPreview(for: subscriber)
        XCTAssertNil(themes.previewing)
        XCTAssertEqual(store().drawn(for: subscriber).id, "flat")
    }

    /// A lapse draws the last free choice, even on a device whose free choice was stored before themes;
    /// resubscribing brings the paid theme back without picking it again.
    func testALapseReturnsToTheLastFreeChoiceAndResubscribingBringsItBack() {
        defaults.set("dark", forKey: "appearance")
        let themes = store()
        themes.record(hasCuratrPro: true, for: subscriber)
        themes.choose(choice("smooth"), for: subscriber)

        themes.record(hasCuratrPro: false, for: subscriber)
        XCTAssertEqual(themes.drawn(for: subscriber).id, "dark")

        themes.record(hasCuratrPro: true, for: subscriber)
        XCTAssertEqual(themes.drawn(for: subscriber).id, "smooth")
    }

    /// Signed out, or another Account without Curatr Pro, draws the last free choice; the subscriber's
    /// theme comes back when it signs back in.
    func testOnlyAnAccountWithCuratrProDrawsAPaidTheme() {
        let themes = store()
        themes.choose(choice("light"), for: subscriber)
        themes.record(hasCuratrPro: true, for: subscriber)
        themes.choose(choice("flat"), for: subscriber)

        XCTAssertEqual(themes.drawn(for: nil).id, "light")
        XCTAssertEqual(themes.drawn(for: other).id, "light")
        XCTAssertEqual(themes.drawn(for: subscriber).id, "flat")
    }

    /// The last known answer is kept on the device, so a subscriber's theme shows from launch and
    /// offline, before the server has been asked again.
    func testTheLastKnownAnswerSurvivesARelaunch() {
        let themes = store()
        themes.record(hasCuratrPro: true, for: subscriber)
        themes.choose(choice("brutalist"), for: subscriber)
        let relaunched = store()
        XCTAssertTrue(relaunched.hasCuratrPro(subscriber))
        XCTAssertFalse(relaunched.hasCuratrPro(other))
        XCTAssertEqual(relaunched.drawn(for: subscriber).id, "brutalist")
    }

    /// What the picker marks as chosen is what's drawn.
    func testThePickerMarksWhatsDrawn() {
        let themes = store()
        themes.choose(choice("dark"), for: nil)
        XCTAssertTrue(themes.isChosen(choice("dark"), for: nil))
        themes.choose(choice("flat"), for: nil)
        XCTAssertTrue(themes.isChosen(choice("flat"), for: nil))
        XCTAssertFalse(themes.isChosen(choice("dark"), for: nil))
    }

    /// Before auth has said who's signed in, the app draws for the Account that was signed in last,
    /// so a subscriber's theme shows from the first frame with no flash of the free look.
    func testAtLaunchTheLastSignedInAccountsThemeDrawsBeforeAuthAnswers() {
        let themes = store()
        themes.choose(choice("light"), for: subscriber)
        themes.record(hasCuratrPro: true, for: subscriber)
        themes.choose(choice("brutalist"), for: subscriber)
        themes.noteSignedIn(subscriber)
        XCTAssertEqual(store().drawnAtLaunch().id, "brutalist")

        themes.noteSignedIn(nil)
        XCTAssertEqual(store().drawnAtLaunch().id, "light")
    }
}
