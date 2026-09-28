import CryptoKit
import Foundation

/// Nonce generation for Sign in with Apple: the raw nonce goes to Supabase's `signInWithIdToken`,
/// while Apple's `ASAuthorizationAppleIDRequest` only ever sees its SHA256 hash — Apple's
/// documented mitigation against the returned identity token being replayed by someone other than
/// the party that started this authorization request.
enum AppleSignInNonce {
    /// A cryptographically random nonce, from the character set Apple's own sample code uses.
    static func randomNonceString(length: Int = 32) -> String {
        precondition(length > 0)
        let charset: [Character] = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVXYZabcdefghijklmnopqrstuvwxyz-._")
        var result = ""
        var remainingLength = length

        while remainingLength > 0 {
            var randomBytes = [UInt8](repeating: 0, count: 16)
            let status = SecRandomCopyBytes(kSecRandomDefault, randomBytes.count, &randomBytes)
            precondition(status == errSecSuccess, "Unable to generate nonce: SecRandomCopyBytes failed with OSStatus \(status)")

            for random in randomBytes where remainingLength > 0 {
                if random < charset.count {
                    result.append(charset[Int(random)])
                    remainingLength -= 1
                }
            }
        }

        return result
    }

    /// The hex-encoded SHA256 digest of `input`, for setting on `ASAuthorizationAppleIDRequest.nonce`.
    static func sha256(_ input: String) -> String {
        let hashed = SHA256.hash(data: Data(input.utf8))
        return hashed.map { String(format: "%02x", $0) }.joined()
    }
}
