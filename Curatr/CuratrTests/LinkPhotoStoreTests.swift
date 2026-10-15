import XCTest
@testable import Curatr

/// Covers `LinkPhotoStore`'s pure encode/decode only — what it asks `sign-photo-urls` for, and how
/// it reads the answer. Which Photos a link signs is decided server-side, and covered by
/// `supabase/tests/database/grant_link_photo_ids.test.sql` and the function's own handler tests.
final class LinkPhotoStoreTests: XCTestCase {
    private let photoID = PhotoID()

    func testAShareLinkAsksByItsTokenForThePhotosLowercasedObjectIDs() throws {
        let body = SignPhotoURLsRequestBody(link: .shareLink(token: "share-token"), photoIDs: [photoID], rendition: .full)

        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(body)) as? [String: Any])

        XCTAssertEqual(json["token"] as? String, "share-token")
        XCTAssertNil(json["grant_link_token"])
        XCTAssertEqual(json["photo_ids"] as? [String], [photoID.objectName])
        XCTAssertEqual(json["rendition"] as? String, "full")
    }

    func testAGrantLinkAsksByItsOwnKeySoTheFunctionChecksItAsAGrantLink() throws {
        let body = SignPhotoURLsRequestBody(link: .grant(token: "grant-token"), photoIDs: [photoID], rendition: .thumbnail)

        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(body)) as? [String: Any])

        XCTAssertEqual(json["grant_link_token"] as? String, "grant-token")
        XCTAssertNil(json["token"])
        XCTAssertEqual(json["rendition"] as? String, "thumbnail")
    }

    func testTheAnswerIsReadByPhotoAndServedFromTheProjectsOwnURL() throws {
        let other = PhotoID()
        let data = Data("""
        {"urls": {
          "\(photoID.objectName)": "http://kong:8000/storage/v1/object/sign/photo/\(photoID.objectName).thumb?token=abc",
          "\(other.objectName)": "http://kong:8000/storage/v1/object/sign/photo/\(other.objectName)?token=def"
        }}
        """.utf8)

        let response = try JSONDecoder().decode(SignPhotoURLsResponse.self, from: data)
        let urls = response.urls(for: [photoID], servedFrom: URL(string: "https://project.supabase.co")!)

        XCTAssertEqual(urls, [
            photoID: URL(string: "https://project.supabase.co/storage/v1/object/sign/photo/\(photoID.objectName).thumb?token=abc")!,
        ])
    }

    func testAPhotoTheLinkDoesntSignIsSimplyAbsent() throws {
        let response = try JSONDecoder().decode(SignPhotoURLsResponse.self, from: Data(#"{"urls": {}}"#.utf8))

        XCTAssertEqual(response.urls(for: [photoID], servedFrom: URL(string: "https://project.supabase.co")!), [:])
    }

    func testAPreviewNeverUploads() async {
        let store = LinkPhotoStore(link: .grant(token: "grant-token"), accountSession: nil)

        do {
            try await store.upload(Data(), for: photoID, as: .full)
            XCTFail("a link's preview is read-only")
        } catch {}
    }
}
