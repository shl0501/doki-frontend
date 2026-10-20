import XCTest
import StoreKit
import StoreKitTest
@testable import dokilabs

/// Xcode의 로컬 거래만 생성한다. Apple 계정 결제나 서버 크레딧 지급을 하지 않는다.
@MainActor
final class CreditStoreKitLocalTests: XCTestCase {
    private let products: [String: Decimal] = [
        "com.dokilabs.credits.110": 1000,
        "com.dokilabs.credits.550": 5000,
        "com.dokilabs.credits.1200": 10000,
        "com.dokilabs.credits.2500": 20000,
        "com.dokilabs.credits.6500": 50000,
    ]

    private func testSession() throws -> SKTestSession {
        let file = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Config/Credits.storekit")
        let session = try SKTestSession(contentsOf: file)
        session.disableDialogs = true
        session.storefront = "KOR"
        session.locale = Locale(identifier: "ko_KR")
        return session
    }

    func testAllFiveProductsUseRegisteredIDsAndKRWPrices() async throws {
        let session = try testSession()
        defer { session.clearTransactions() }
        let loaded = try await Product.products(for: Set(products.keys))
        XCTAssertEqual(Set(loaded.map(\.id)), Set(products.keys))
        for item in loaded {
            XCTAssertEqual(item.type, .consumable)
            XCTAssertEqual(item.price, products[item.id])
            XCTAssertEqual(item.priceFormatStyle.currencyCode, "KRW")
            XCTAssertFalse(item.displayPrice.isEmpty)
        }
    }

    func testLocalTransactionKeepsAccountTokenAndNeverChangesServerBalance() async throws {
        let session = try testSession()
        defer { session.clearTransactions() }
        let token = UUID()
        let before = CreditPurchaseStore.shared.lastKnownBalance
        let transaction = try await session.buyProduct(identifier: "com.dokilabs.credits.110", options: [.appAccountToken(token)])
        XCTAssertEqual(transaction.environment, .xcode)
        XCTAssertEqual(transaction.appAccountToken, token)
        await CreditPurchaseStore.shared.resendUnfinished()
        XCTAssertEqual(CreditPurchaseStore.shared.lastKnownBalance, before)
        var unfinished = Set<UInt64>()
        for await result in Transaction.unfinished {
            if case .verified(let item) = result { unfinished.insert(item.id) }
        }
        XCTAssertTrue(unfinished.contains(transaction.id), "Local transaction must not be treated as a delivered server purchase")
    }
}
