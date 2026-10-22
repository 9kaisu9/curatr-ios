import UIKit
import XCTest
@testable import Curatr

final class InteractivePopGestureTests: XCTestCase {
    /// Only a stack showing a `CuratrNavBar` screen takes over its swipe-back: the camera's and the
    /// system pickers' navigation controllers keep UIKit's own.
    func testANavigationControllerLeftAloneKeepsUIKitsOwnSwipeBack() {
        let navigation = UINavigationController(rootViewController: UIViewController())
        navigation.loadViewIfNeeded()

        let delegate = navigation.interactivePopGestureRecognizer?.delegate
        XCTAssertFalse(delegate is UINavigationController)
        XCTAssertFalse(delegate is InteractivePopGesture.Delegate)
    }

    func testSwipeBackBeginsOnlyWithAScreenToGoBackTo() throws {
        let navigation = UINavigationController(rootViewController: UIViewController())
        InteractivePopGesture.install(on: navigation)
        let swipe = try XCTUnwrap(navigation.interactivePopGestureRecognizer)

        XCTAssertFalse(try shouldBegin(swipe))
        navigation.pushViewController(UIViewController(), animated: false)
        XCTAssertTrue(try shouldBegin(swipe))
    }

    /// Entry detail mid-edit: leaving is Cancel's job.
    func testSwipeBackDoesntBeginWhileTheScreenHidesItsBackButton() throws {
        let navigation = UINavigationController(rootViewController: UIViewController())
        let editing = UIViewController()
        editing.navigationItem.hidesBackButton = true
        navigation.pushViewController(editing, animated: false)
        InteractivePopGesture.install(on: navigation)

        XCTAssertFalse(try shouldBegin(XCTUnwrap(navigation.interactivePopGestureRecognizer)))
    }

    /// Every `CuratrNavBar` screen installs it as it appears; the stack keeps the first.
    func testInstallingAgainKeepsTheSameDelegate() throws {
        let navigation = UINavigationController(rootViewController: UIViewController())
        InteractivePopGesture.install(on: navigation)
        let first = try XCTUnwrap(navigation.interactivePopGestureRecognizer?.delegate)
        InteractivePopGesture.install(on: navigation)

        XCTAssertTrue(navigation.interactivePopGestureRecognizer?.delegate === first)
    }

    /// The delegate is held weakly by the gesture, so the navigation controller keeps it alive.
    func testTheDelegateLivesAsLongAsItsNavigationController() {
        let navigation = UINavigationController(rootViewController: UIViewController())
        autoreleasepool { InteractivePopGesture.install(on: navigation) }

        XCTAssertNotNil(navigation.interactivePopGestureRecognizer?.delegate)
    }

    private func shouldBegin(_ swipe: UIGestureRecognizer) throws -> Bool {
        let delegate = try XCTUnwrap(swipe.delegate)
        return try XCTUnwrap(delegate.gestureRecognizerShouldBegin?(swipe))
    }
}
