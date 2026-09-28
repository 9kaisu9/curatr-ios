import AuthenticationServices
import Foundation

/// What `SignInView` shows when Sign in with Apple doesn't end in a session — a plain classification
/// so the message-picking logic is a pure function, independent of `ASAuthorizationController`
/// itself. Cancelling (dismissing the system sheet, tapping outside it) and an actual failure (no
/// connection, Supabase rejecting the token, ...) are kept distinct: both need a clear message per
/// #64's acceptance criteria, but they're not the same event.
enum SignInWithAppleFailure: Equatable {
    case cancelled
    case failed

    static func classify(_ error: Error) -> SignInWithAppleFailure {
        if let authorizationError = error as? ASAuthorizationError, authorizationError.code == .canceled {
            return .cancelled
        }
        return .failed
    }

    var message: String {
        switch self {
        case .cancelled:
            return "Sign in with Apple was cancelled."
        case .failed:
            return "Sign in with Apple didn't work. Please try again."
        }
    }
}
