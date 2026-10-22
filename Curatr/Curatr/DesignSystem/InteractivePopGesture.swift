import SwiftUI
import UIKit

/// Hiding the system navigation bar leaves the interactive pop gesture without the delegate that
/// lets it begin, so the edge-swipe "back" silently stops working on every `CuratrNavBar` screen.
/// Each `CuratrNavBar` screen puts this behind itself, and as it appears its navigation controller
/// gets a delegate of Curatr's: the swipe may begin whenever there's a screen to go back to, unless
/// that screen hides its back button — Entry detail mid-edit, where leaving is Cancel's job.
///
/// Only those stacks: the camera's and the system pickers' navigation controllers keep UIKit's own.
struct InteractivePopGesture: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Installer { Installer() }

    func updateUIViewController(_ installer: Installer, context: Context) {}

    /// Gives `navigationController`'s swipe-back Curatr's delegate, once; it keeps it for its life.
    static func install(on navigationController: UINavigationController) {
        guard let swipe = navigationController.interactivePopGestureRecognizer,
              !(swipe.delegate is Delegate) else { return }
        let delegate = Delegate(navigationController: navigationController)
        // The gesture holds its delegate weakly, so the navigation controller holds it instead.
        objc_setAssociatedObject(navigationController, &Delegate.key, delegate, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
        swipe.delegate = delegate
    }

    /// An invisible child of the screen, there only to reach its navigation controller.
    final class Installer: UIViewController {
        override func loadView() {
            view = UIView()
            view.isUserInteractionEnabled = false
        }

        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            if let navigationController { InteractivePopGesture.install(on: navigationController) }
        }
    }

    final class Delegate: NSObject, UIGestureRecognizerDelegate {
        nonisolated(unsafe) static var key: UInt8 = 0

        private weak var navigationController: UINavigationController?

        init(navigationController: UINavigationController) {
            self.navigationController = navigationController
        }

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let navigationController else { return false }
            // Not while a push or pop is still animating: a swipe begun then can leave the stack frozen.
            return navigationController.viewControllers.count > 1
                && navigationController.transitionCoordinator == nil
                && navigationController.topViewController?.navigationItem.hidesBackButton != true
        }

        /// A drag in from the edge is back before it's anything else — over Pick on map's map, whose
        /// own pan would otherwise take it. Only an edge touch keeps others waiting: anywhere else
        /// the pop gesture fails at once.
        func gestureRecognizer(
            _ gestureRecognizer: UIGestureRecognizer,
            shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer
        ) -> Bool {
            true
        }
    }
}
