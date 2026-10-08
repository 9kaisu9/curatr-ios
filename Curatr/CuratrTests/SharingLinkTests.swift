import XCTest
@testable import Curatr

final class SharingLinkTests: XCTestCase {
    func testAGrantLinkRoundTripsThroughItsURL() {
        let link = SharingLink.grant(token: "abc_DEF-123")

        XCTAssertEqual(link.url.absoluteString, "curatr://grant/abc_DEF-123")
        XCTAssertEqual(SharingLink(url: link.url), link)
    }

    func testAShareLinkRoundTripsThroughItsURL() {
        let link = SharingLink.shareLink(token: "abc_DEF-123")

        XCTAssertEqual(link.url.absoluteString, "curatr://share/abc_DEF-123")
        XCTAssertEqual(SharingLink(url: link.url), link)
    }

    func testAURLOfAnotherSchemeIsNotASharingLink() {
        XCTAssertNil(SharingLink(url: URL(string: "https://grant/abc")!))
    }

    func testAnUnknownKindOfCuratrLinkIsNotASharingLink() {
        XCTAssertNil(SharingLink(url: URL(string: "curatr://profile/abc")!))
    }

    func testALinkWithNoTokenIsNotASharingLink() {
        XCTAssertNil(SharingLink(url: URL(string: "curatr://grant")!))
        XCTAssertNil(SharingLink(url: URL(string: "curatr://grant/")!))
    }

    func testALinkWithMoreThanATokenIsNotASharingLink() {
        XCTAssertNil(SharingLink(url: URL(string: "curatr://grant/abc/def")!))
    }
}
