import XCTest
@testable import dokilabs

final class CharacterProfileAPITests: XCTestCase {
    func testRequestBypassesLocalCacheAndCarriesAuthentication() throws {
        let baseURL = try XCTUnwrap(URL(string: "http://127.0.0.1:8000"))

        let request = CharacterProfileAPI.makeRequest(
            baseURL: baseURL,
            characterID: 7,
            accessToken: "access-token"
        )

        XCTAssertEqual(request.url?.absoluteString, "http://127.0.0.1:8000/api/v1/characters/7")
        XCTAssertEqual(request.httpMethod, "GET")
        XCTAssertEqual(request.cachePolicy, .reloadIgnoringLocalCacheData)
        XCTAssertEqual(request.value(forHTTPHeaderField: "Cache-Control"), "no-cache")
        XCTAssertEqual(
            request.value(forHTTPHeaderField: "Authorization"),
            "Bearer access-token"
        )
    }
}
