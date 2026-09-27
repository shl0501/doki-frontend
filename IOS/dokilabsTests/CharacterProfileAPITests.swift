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
    func testShortFeedPreservesSavedLikeAndUsesVideoInsteadOfThumbnail() throws {
        let json = #"{"id":42,"character_id":2,"liked":true,"media_type":"video","video_url":"https://example.invalid/clip.mp4","thumbnail_url":"https://example.invalid/thumb.jpg"}"#.data(using: .utf8)!
        let feed = try JSONDecoder().decode(ShortsFeedItem.self, from: json)
        let item = ShortItem(feed: feed)
        XCTAssertTrue(item.isLiked)
        XCTAssertFalse(item.isPhoto)
        XCTAssertEqual(item.videoURL?.pathExtension, "mp4")
        XCTAssertNotEqual(item.videoURL, item.thumbnailURL)
    }

    @MainActor
    func testShortStoreKeepsLikeAcrossPlayerReentryWithoutChangingOtherItems() throws {
        let json = #"[{"id":1,"liked":false},{"id":2,"liked":true}]"#.data(using: .utf8)!
        let rows = try JSONDecoder().decode([ShortsFeedItem].self, from: json)
        let store = ShortsStore()
        store.seed(rows.map(ShortItem.init(feed:)))
        store.setLiked(1, liked: true)
        XCTAssertEqual(store.items.filter(\.isLiked).map(\.id), [1, 2])
        store.setLiked(2, liked: false)
        XCTAssertEqual(store.items.filter(\.isLiked).map(\.id), [1])
    }
}
