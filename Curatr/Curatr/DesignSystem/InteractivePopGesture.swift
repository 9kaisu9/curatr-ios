import UIKit

/// Hiding the system navigation bar leaves the interactive pop gesture without the delegate that
/// lets it begin, so the edge-swipe "back" silently stops working on every `CuratrNavBar` screen.
/// Every navigation controller in the app becomes that delegate instead: the swipe may begin
/// whenever there's a screen to go back to, unless that screen hides its back button — Entry
/// detail mid-edit, where leaving is Cancel's job.
extension UINavigationController: @retroactive UIGestureRecognizerDelegate {
    override open func viewDidLoad() {
        super.viewDidLoad()
        interactivePopGestureRecognizer?.delegate = self
    }

    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        guard gestureRecognizer === interactivePopGestureRecognizer else { return true }
        // Not while a push or pop is still animating: a swipe begun then can leave the stack frozen.
        return viewControllers.count > 1
            && transitionCoordinator == nil
            && topViewController?.navigationItem.hidesBackButton != true
    }

    /// A drag in from the edge is back before it's anything else — over Pick on map's map, whose
    /// own pan would otherwise take it. Only an edge touch keeps others waiting: anywhere else the
    /// pop gesture fails at once.
    public func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer
    ) -> Bool {
        gestureRecognizer === interactivePopGestureRecognizer
    }
}
