import XCTest
@testable import Curatr

final class ProfileLinkTests: XCTestCase {
    func testAProfileLinkRoundTripsThroughItsURL() {
        let link = ProfileLink(handle: "kai_su2")

        XCTAssertEqual(link.url.absoluteString, "curatr://profile/kai_su2")
        XCTAssertEqual(ProfileLink(url: link.url), link)
    }

    func testAHandleIsFoundWhateverItsCase() {
        XCTAssertEqual(ProfileLink(url: URL(string: "curatr://profile/KaiSu")!), ProfileLink(handle: "kaisu"))
    }

    func testAnythingButAWellFormedHandleIsNotAProfileLink() {
        XCTAssertNil(ProfileLink(url: URL(string: "curatr://share/kaisu")!))
        XCTAssertNil(ProfileLink(url: URL(string: "https://profile/kaisu")!))
        XCTAssertNil(ProfileLink(url: URL(string: "curatr://profile/")!))
        XCTAssertNil(ProfileLink(url: URL(string: "curatr://profile/ab")!))
        XCTAssertNil(ProfileLink(url: URL(string: "curatr://profile/kai-su")!))
        XCTAssertNil(ProfileLink(url: URL(string: "curatr://profile/kaisu/lists")!))
    }
}
