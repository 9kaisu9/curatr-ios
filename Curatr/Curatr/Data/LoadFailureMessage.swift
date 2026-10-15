import Foundation

extension Error {
    /// What a screen shows for a load that threw this — or `nil` when the load was cancelled, which
    /// a screen leaves unshown.
    ///
    /// A screen loads in a `.task`, which SwiftUI cancels when the screen goes away before the load
    /// finishes — moving through the app quickly does it routinely. The cancelled request still
    /// throws, and the repositories classify it like any other failure (`loadFailed`), so the error
    /// alone can't tell it apart from a dropped connection; whether the task was cancelled can.
    /// Nothing is lost by staying quiet: the screen loads again when it reappears.
    var loadFailureMessage: String? {
        Task.isCancelled ? nil : localizedDescription
    }
}
