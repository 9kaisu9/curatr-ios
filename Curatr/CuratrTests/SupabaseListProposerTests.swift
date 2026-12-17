import Supabase
import XCTest
@testable import Curatr

/// The app's side of `propose-list` (#245): its answer read into a `ListProposal`, and its refusals
/// into the messages Create List shows.
final class SupabaseListProposerTests: XCTestCase {
    func testReadsTheFunctionsAnswer() throws {
        let json = #"""
        {"name":"Ramen Shops","symbol":"fork.knife","description":"Every bowl","rating_enabled":true,
         "places_enabled":false,"fields":[
           {"name":"Broth","type":"single_select","options":["Tonkotsu","Shoyu"],"lower_bound":null,"upper_bound":null},
           {"name":"Spice","type":"number","options":[],"lower_bound":1,"upper_bound":10},
           {"name":"Visited","type":"date","options":[],"lower_bound":null,"upper_bound":null}
         ]}
        """#
        let response = try JSONDecoder().decode(ProposeListResponse.self, from: Data(json.utf8))

        XCTAssertEqual(response.proposal, ListProposal(
            name: "Ramen Shops",
            symbol: "fork.knife",
            description: "Every bowl",
            ratingEnabled: true,
            placesEnabled: false,
            fields: [
                .init(name: "Broth", type: .singleSelect, options: ["Tonkotsu", "Shoyu"]),
                .init(name: "Spice", type: .number, lowerBound: 1, upperBound: 10),
                .init(name: "Visited", type: .date),
            ]
        ))
    }

    /// The server checks types already; one this app build doesn't know is dropped, not fatal.
    func testSkipsAFieldTypeThisBuildDoesntKnow() throws {
        let json = #"""
        {"name":"Books","symbol":null,"description":"","rating_enabled":false,"places_enabled":false,"fields":[
           {"name":"Mood","type":"emoji","options":[],"lower_bound":null,"upper_bound":null},
           {"name":"Author","type":"text","options":[],"lower_bound":null,"upper_bound":null}
        ]}
        """#
        let response = try JSONDecoder().decode(ProposeListResponse.self, from: Data(json.utf8))

        XCTAssertEqual(response.proposal.fields.map(\.name), ["Author"])
        XCTAssertNil(response.proposal.symbol)
    }

    func testSendsTheDescriptionWithEveryOfferedSymbol() throws {
        let body = ProposeListRequestBody(description: "ramen")
        let json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(body)) as? [String: Any]

        XCTAssertEqual(json?["description"] as? String, "ramen")
        XCTAssertEqual(json?["symbols"] as? [String], ListSymbolCatalog.all.map(\.name))
    }

    func testTheDaysLimitSaysHowManyAndWhenToTryAgain() {
        let error = ListProposerError.classify(
            FunctionsError.httpError(code: 429, data: Data(#"{"error":"daily_limit_reached","limit":10}"#.utf8))
        )
        XCTAssertEqual(error, .dailyLimitReached(limit: 10))
        XCTAssertEqual(error.localizedDescription, "You've described 10 Lists today, try again tomorrow")
    }

    func testAnyOtherFailureStartsFromABlankList() {
        for error: Error in [
            FunctionsError.httpError(code: 422, data: Data(#"{"error":"nothing_usable"}"#.utf8)),
            FunctionsError.httpError(code: 502, data: Data()),
            URLError(.notConnectedToInternet),
        ] {
            let classified = ListProposerError.classify(error)
            XCTAssertEqual(classified, .failed)
            XCTAssertEqual(classified.localizedDescription, "Couldn't propose a List, start from here")
        }
    }

    func testTranscribingADescriptionPastTheLimitSaysSoToo() {
        XCTAssertEqual(
            TranscriberError.classify(
                FunctionsError.httpError(code: 429, data: Data(#"{"error":"daily_limit_reached","limit":10}"#.utf8))
            ).localizedDescription,
            "You've described 10 Lists today, try again tomorrow"
        )
    }
}
