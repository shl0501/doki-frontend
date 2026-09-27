import XCTest
@testable import dokilabs

final class ShortsPaginationTests: XCTestCase {
    @MainActor
    func testFailedPageKeepsItemsAndRetriesSameCursor() async throws {
        let first = try JSONDecoder().decode(ShortsListResponse.self,
            from: Data(#"{"shorts":[{"id":1}],"next_cursor":"page2"}"#.utf8))
        let last = try JSONDecoder().decode(ShortsListResponse.self,
            from: Data(#"{"shorts":[{"id":2}],"next_cursor":null}"#.utf8))
        var cursors: [String?] = []
        let store = ShortsStore { _, cursor in
            cursors.append(cursor)
            if cursors.count == 1 { return first }
            if cursors.count == 2 { throw URLError(.notConnectedToInternet) }
            return last
        }
        await store.load()
        await store.loadMore()
        XCTAssertEqual(store.items.map(\.id), [1])
        XCTAssertTrue(store.loadError)
        XCTAssertTrue(store.hasMore)
        XCTAssertFalse(store.loading)
        await store.retry()
        XCTAssertEqual(cursors, [nil, "page2", "page2"])
        XCTAssertEqual(store.items.map(\.id), [1, 2])
        XCTAssertFalse(store.loadError)
        XCTAssertFalse(store.hasMore)
        await store.load()
        XCTAssertEqual(cursors.count, 3)
    }

    @MainActor
    func testInitialFailureCanRetryWithoutLosingLoadingState() async throws {
        let response = try JSONDecoder().decode(ShortsListResponse.self,
            from: Data(#"{"shorts":[{"id":1}],"next_cursor":null}"#.utf8))
        var attempts = 0
        var store: ShortsStore!
        store = ShortsStore { _, cursor in
            XCTAssertTrue(store.loading)
            XCTAssertNil(cursor)
            attempts += 1
            if attempts == 1 { throw URLError(.timedOut) }
            return response
        }
        await store.load()
        XCTAssertTrue(store.loadError)
        await store.retry()
        XCTAssertFalse(store.loadError)
        XCTAssertFalse(store.loading)
        XCTAssertEqual(store.items.map(\.id), [1])
    }
}
