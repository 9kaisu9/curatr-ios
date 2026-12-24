import Foundation
import Supabase
import XCTest
@testable import Curatr

/// Covers what a launch makes of the session a previous one left behind, once its hour-long access
/// token has run out — the usual case for anyone opening the app the next day.
@MainActor
final class AuthSessionRestoreTests: XCTestCase {
    override func tearDown() {
        StubbedAuthServer.answer = nil
        super.tearDown()
    }

    func testOpeningTheAppOfflineWithAnExpiredTokenKeepsTheAccountSignedIn() async throws {
        let storage = InMemorySessionStorage()
        let accountID = try await storeExpiredSession(in: storage)

        StubbedAuthServer.answer = { _ in throw URLError(.notConnectedToInternet) }
        let store = AuthSessionStore(client: makeClient(storage: storage))
        await store.waitUntilRestored()

        XCTAssertEqual(store.accountSession?.accountID.rawValue, accountID)
    }

    /// The other side of trusting the stored session: one the server has since ended — revoked, or
    /// its Account deleted — still leads back to sign-in as soon as the server says so.
    func testAnExpiredSessionTheServerHasEndedSignsOut() async throws {
        let storage = InMemorySessionStorage()
        _ = try await storeExpiredSession(in: storage)

        StubbedAuthServer.answer = { _ in
            (400, #"{"code":"refresh_token_not_found","message":"Invalid Refresh Token"}"#)
        }
        let store = AuthSessionStore(client: makeClient(storage: storage))
        await store.waitUntilRestored()

        for _ in 0..<100 where store.accountSession != nil {
            try await Task.sleep(for: .milliseconds(20))
        }
        XCTAssertNil(store.accountSession)
    }

    private func makeClient(storage: InMemorySessionStorage) -> SupabaseClient {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubbedAuthServer.self]
        return SupabaseConfig.makeClient(
            url: URL(string: "https://project.example.test")!,
            anonKey: "anon",
            storage: storage,
            session: URLSession(configuration: configuration)
        )
    }

    /// Signs in against a server whose tokens are already an hour old, as storage would hold one the
    /// next day.
    private func storeExpiredSession(in storage: InMemorySessionStorage) async throws -> UUID {
        let accountID = UUID()
        let expiry = Int(Date().timeIntervalSince1970) - 3600
        StubbedAuthServer.answer = { _ in
            (200, """
            {"access_token":"expired","token_type":"bearer","expires_in":3600,"expires_at":\(expiry),
             "refresh_token":"refresh","user":{"id":"\(accountID.uuidString)","aud":"authenticated",
             "app_metadata":{},"user_metadata":{},"created_at":"2026-01-01T00:00:00Z",
             "updated_at":"2026-01-01T00:00:00Z"}}
            """)
        }
        _ = try await makeClient(storage: storage).auth.signIn(email: "someone@example.com", password: "stubbed")
        return accountID
    }
}

/// Session storage in place of the Keychain, shared between two clients as it is between launches.
private final class InMemorySessionStorage: AuthLocalStorage, @unchecked Sendable {
    private var items: [String: Data] = [:]
    private let lock = NSLock()

    func store(key: String, value: Data) throws { lock.withLock { items[key] = value } }
    func retrieve(key: String) throws -> Data? { lock.withLock { items[key] } }
    func remove(key: String) throws { lock.withLock { items[key] = nil } }
}

/// Answers every request with `answer`, never reaching a network.
private final class StubbedAuthServer: URLProtocol {
    nonisolated(unsafe) static var answer: ((URLRequest) throws -> (status: Int, body: String))?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        do {
            guard let answer = Self.answer else { throw URLError(.cancelled) }
            let (status, body) = try answer(request)
            let response = HTTPURLResponse(
                url: request.url!, statusCode: status, httpVersion: nil,
                headerFields: ["Content-Type": "application/json", "X-Supabase-Api-Version": "2024-01-01"]
            )!
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: Data(body.utf8))
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}
