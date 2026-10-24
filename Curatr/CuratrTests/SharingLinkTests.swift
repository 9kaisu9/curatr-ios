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
        XCTAssertNil(SharingLink(url: URL(string: "ftp://getcuratr.app/share/abc")!))
    }

    // MARK: Universal Links (#108)

    func testAShareLinkPageURLOpensItsList() {
        // The app subdomain's is the Smart App Banner's, when there is one (#150).
        for host in ["getcuratr.app", "app.getcuratr.app"] {
            let opening = SharingLink.opening(URL(string: "https://\(host)/share/abc_DEF-123")!)

            XCTAssertEqual(opening?.link, .shareLink(token: "abc_DEF-123"), host)
            XCTAssertEqual(opening?.watchOnOpen, false, host)
        }
    }

    func testAnEntryPageURLOpensItsList() {
        let url = URL(string: "https://getcuratr.app/share/abc/3f1c2a9e-7b4d-4e8a-9c21-5d6e7f8a9b0c")!

        XCTAssertEqual(SharingLink(url: url), .shareLink(token: "abc"))
    }

    func testAWatchLinkOpensItsListAndWatchesIt() {
        for host in ["app.getcuratr.app", "getcuratr.app"] {
            let opening = SharingLink.opening(URL(string: "https://\(host)/watch/abc_DEF-123")!)

            XCTAssertEqual(opening?.link, .shareLink(token: "abc_DEF-123"), host)
            XCTAssertEqual(opening?.watchOnOpen, true, host)
        }
    }

    func testACustomSchemeLinkNeverWatchesOnOpen() {
        XCTAssertEqual(SharingLink.opening(URL(string: "curatr://share/abc")!)?.watchOnOpen, false)
        XCTAssertEqual(SharingLink.opening(URL(string: "curatr://grant/abc")!)?.watchOnOpen, false)
    }

    func testAnotherDomainsShareURLIsNotASharingLink() {
        XCTAssertNil(SharingLink(url: URL(string: "https://example.com/share/abc")!))
    }

    /// curatr.io is an unrelated business's domain, never Curatr's (#35).
    func testTheRetiredCuratrIoDomainIsNotASharingLink() {
        for host in ["curatr.io", "app.curatr.io"] {
            XCTAssertNil(SharingLink(url: URL(string: "https://\(host)/share/abc")!), host)
            XCTAssertNil(SharingLink(url: URL(string: "https://\(host)/watch/abc")!), host)
            XCTAssertNil(
                SharingLink(url: URL(string: "https://\(host)/share/abc/3f1c2a9e-7b4d-4e8a-9c21-5d6e7f8a9b0c")!),
                host
            )
        }
    }

    func testAnUnknownCuratrPageIsNotASharingLink() {
        XCTAssertNil(SharingLink(url: URL(string: "https://getcuratr.app/report/abc")!))
        XCTAssertNil(SharingLink(url: URL(string: "https://getcuratr.app/grant/abc")!))
        XCTAssertNil(SharingLink(url: URL(string: "https://getcuratr.app/@kaisu")!))
    }

    func testAWebLinkWithNoTokenOrTooMuchIsNotASharingLink() {
        XCTAssertNil(SharingLink(url: URL(string: "https://getcuratr.app/share")!))
        XCTAssertNil(SharingLink(url: URL(string: "https://getcuratr.app/share/")!))
        XCTAssertNil(SharingLink(url: URL(string: "https://app.getcuratr.app/watch/abc/def")!))
        XCTAssertNil(SharingLink(url: URL(string: "https://getcuratr.app/share/abc/def/ghi")!))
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
