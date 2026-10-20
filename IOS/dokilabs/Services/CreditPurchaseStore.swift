import Foundation
import Observation
import StoreKit

/// 크레딧 충전(소모성 인앱결제, StoreKit 2).
///
/// 크레딧은 **서버가 지급한다.** 앱은 Apple 이 서명한 거래(JWS)를 서버에 넘기고,
/// 서버가 "지급했다"고 답한 뒤에만 `finish()` 한다. 서버에 못 닿았으면 끝내지 않는다 —
/// 끝나지 않은 거래는 다음 실행 때 `Transaction.unfinished` 로 다시 보인다. 서버는
/// 같은 거래를 두 번 받으면 `already_granted` 로 답하므로 여러 번 보내도 안전하다.
@MainActor
@Observable
final class CreditPurchaseStore {
    static let shared = CreditPurchaseStore()

    /// 충전 시트 한 칸. 가격은 스토어가 준 현지 가격(`displayPrice`)이다 —
    /// 서버 원화 가격을 보여 주면 해외 계정에서 실제 청구액과 달라진다.
    struct Item: Identifiable {
        let id: Int
        let credits: Int
        let product: Product
        var displayPrice: String { product.displayPrice }
        var productID: String { product.id }
    }

    enum Outcome {
        case granted(balance: Int)
        case cancelled
        /// 보호자 승인(Ask to Buy) 대기. 승인되면 `Transaction.updates` 로 들어온다.
        case pending
        case awaitingDelivery
        case failed(message: String)
    }

    private(set) var items: [Item] = []
    private(set) var isLoading = false
    private(set) var loadFailed = false
    /// 지금 결제 중인 상품. 중복 탭을 막는다.
    private(set) var purchasingProductID: String?
    /// 마지막으로 서버가 알려 준 잔액. 백그라운드 재전송이 성공하면 화면이 이것으로 갱신한다.
    private(set) var lastKnownBalance: Int?

    private var updatesTask: Task<Void, Never>?
    /// 같은 거래를 동시에 두 번 보내지 않는다(구매 결과와 updates 가 겹칠 수 있다).
    private var deliveryTasks: [UInt64: Task<Int?, Never>] = [:]
    private var preparedMemberID: Int?
    private var backendStatus: CreditPurchaseAPI.Status?
    private var deliveryFailures: [UInt64: String] = [:]
    private(set) var backendNotice: String?
    private(set) var isRetryingDeliveries = false
    var hasPendingDelivery: Bool { !deliveryFailures.isEmpty }
    var deliveryNotice: String? { deliveryFailures.sorted { $0.key < $1.key }.first?.value }
    var canPurchase: Bool {
        !AppConfig.localStoreKitPreview && backendStatus?.canPurchase == true &&
        preparedMemberID == TokenStore.member?.id && !TokenStore.isGuest
    }

    private init() {}

    // MARK: - 시작

    /// 앱 시작 시 한 번. `Transaction.updates` 를 듣고, 끝나지 않은 거래를 서버에 다시 보낸다.
    func start() {
        guard updatesTask == nil else { return }
        updatesTask = Task {
            for await result in Transaction.updates {
                await self.handle(result)
            }
        }
        Task { await resendUnfinished() }
    }

    /// 네트워크 끊김·앱 종료로 서버에 못 보낸 거래를 다시 보낸다.
    func resendUnfinished() async {
        guard !isRetryingDeliveries else { return }
        isRetryingDeliveries = true
        defer { isRetryingDeliveries = false }
        for await result in Transaction.unfinished {
            await handle(result)
        }
    }

    // MARK: - 상품

    func loadProducts() async {
        guard !isLoading, purchasingProductID == nil else { return }
        backendStatus = nil
        preparedMemberID = nil
        backendNotice = nil
        guard AppConfig.creditPurchaseEnabled else {
            items = []
            loadFailed = false
            return
        }
        items = []
        loadFailed = false
        isLoading = true
        defer { isLoading = false }
        do {
            let packages: [Package]
            if AppConfig.localStoreKitPreview {
                packages = Self.localPackages
                backendNotice = "로컬 상품 미리보기예요. 실제 구매와 크레딧 지급은 Sandbox에서 검증해 주세요."
            } else {
                guard !TokenStore.isGuest, let memberID = TokenStore.member?.id else {
                    throw CreditPurchaseAPI.Failure.loginRequired
                }
                let status = try await CreditPurchaseAPI().status(memberID: memberID)
                backendStatus = status
                preparedMemberID = memberID
                if !status.canPurchase { backendNotice = "결제 서버를 준비 중이에요. 잠시 후 다시 시도해 주세요." }
                packages = try await Self.fetchPackages()
                guard TokenStore.member?.id == memberID, !TokenStore.isGuest else {
                    throw CreditPurchaseAPI.Failure.sessionChanged
                }
            }
            let ids = packages.compactMap(\.storeProductID)
            guard !ids.isEmpty else {
                items = []
                loadFailed = false
                return
            }
            let products = try await Product.products(for: Set(ids))
            let byID = Dictionary(products.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            // 서버 순서를 따르고, 스토어에 없는 상품(심사 전·ID 오타)은 빼 둔다 —
            // 눌러도 결제가 안 되는 칸은 2.1 로 읽힌다.
            items = packages.compactMap { package in
                guard let id = package.storeProductID, let product = byID[id] else { return nil }
                return Item(id: package.id, credits: package.credits, product: product)
            }
            loadFailed = false
        } catch is CancellationError {
            return
        } catch {
            AppTrace.record(error, context: "크레딧 상품")
            loadFailed = true
            backendStatus = nil
            backendNotice = (error as? CreditPurchaseAPI.Failure)?.message ?? "결제 서버를 확인하지 못했어요. 다시 시도해 주세요."
        }
    }

    // MARK: - 구매

    func purchase(_ item: Item) async -> Outcome {
        guard AppConfig.creditPurchaseEnabled, !AppConfig.localStoreKitPreview,
              !TokenStore.isGuest, let memberID = TokenStore.member?.id,
              purchasingProductID == nil else {
            return .failed(message: "회원 로그인 후 구매해 주세요.")
        }
        purchasingProductID = item.product.id
        defer { purchasingProductID = nil }

        let result: Product.PurchaseResult
        do {
            // 화면을 오래 열어둔 동안 서버 설정이나 로그인 계정이 바뀌었을 수 있다.
            let status = try await CreditPurchaseAPI().status(memberID: memberID)
            guard status.canPurchase else {
                return .failed(message: "결제 서버를 준비 중이에요. 잠시 후 다시 시도해 주세요.")
            }
            result = try await item.product.purchase(options: [.appAccountToken(status.appAccountToken)])
        } catch {
            AppTrace.record(error, context: "인앱결제")
            return .failed(message: (error as? CreditPurchaseAPI.Failure)?.message ?? "결제를 완료하지 못했어요. 다시 시도해 주세요.")
        }

        switch result {
        case .success(let verification):
            guard case .verified(let transaction) = verification else {
                // 서명 검증 실패. 지급도 finish 도 하지 않는다.
                return .failed(message: "결제 정보를 확인하지 못했어요. 고객문의로 연락해 주세요.")
            }
            if let balance = await deliver(transaction, jws: verification.jwsRepresentation) {
                return .granted(balance: balance)
            }
            return .awaitingDelivery
        case .userCancelled:
            return .cancelled
        case .pending:
            return .pending
        @unknown default:
            return .failed(message: "결제를 완료하지 못했어요. 다시 시도해 주세요.")
        }
    }

    // MARK: - 서버 지급

    private func handle(_ result: VerificationResult<Transaction>) async {
        guard case .verified(let transaction) = result else { return }
        _ = await deliver(transaction, jws: result.jwsRepresentation)
    }

    /// 서버에 거래를 보내고, 지급이 확인되면 `finish()` 한다. 지급 후 잔액을 돌려준다.
    private func deliver(_ transaction: Transaction, jws: String) async -> Int? {
        guard transaction.productType == .consumable else { return nil }
        // Xcode가 서명한 로컬 거래는 운영 서버에 보내거나 실제 잔액에 반영하지 않는다.
        guard transaction.environment != .xcode else { return nil }
        if transaction.revocationDate != nil {
            await transaction.finish()
            deliveryFailures.removeValue(forKey: transaction.id)
            return nil
        }
        guard !TokenStore.isGuest, let memberID = TokenStore.member?.id, TokenStore.accessToken != nil else { return nil }
        if let task = deliveryTasks[transaction.id] { return await task.value }
        let task = Task<Int?, Never> {
            do {
                let grant = try await CreditPurchaseAPI().grant(jws: jws, memberID: memberID)
                await transaction.finish()
                self.deliveryFailures.removeValue(forKey: transaction.id)
                // finish를 기다리는 동안에도 계정이 바뀔 수 있다.
                if TokenStore.member?.id == memberID, !TokenStore.isGuest {
                    self.lastKnownBalance = grant.balance
                    NotificationCenter.default.post(name: .creditBalanceChanged, object: grant.balance)
                    return grant.balance
                }
                return nil
            } catch {
                // finish하지 않는다. 앱 재실행·로그인·수동 재시도로 복구한다.
                self.deliveryFailures[transaction.id] = (error as? CreditPurchaseAPI.Failure)?.message ?? "크레딧 지급을 확인하지 못했어요. 다시 시도해 주세요."
                AppTrace.record(error, context: "인앱결제 지급")
                return nil
            }
        }
        deliveryTasks[transaction.id] = task
        let balance = await task.value
        deliveryTasks.removeValue(forKey: transaction.id)
        return balance
    }

    // MARK: - API

    private struct Package: Decodable {
        let id: Int
        let credits: Int
        let storeProductID: String?

        enum CodingKeys: String, CodingKey {
            case id, credits
            case storeProductID = "store_product_id"
        }
    }

    private static let localPackages: [Package] = [
        Package(id: 5, credits: 110, storeProductID: "com.dokilabs.credits.110"),
        Package(id: 201, credits: 550, storeProductID: "com.dokilabs.credits.550"),
        Package(id: 202, credits: 1200, storeProductID: "com.dokilabs.credits.1200"),
        Package(id: 203, credits: 2500, storeProductID: "com.dokilabs.credits.2500"),
        Package(id: 204, credits: 6500, storeProductID: "com.dokilabs.credits.6500"),
    ]

    /// GET /api/v1/credits/packages — iOS 요청에만 `store_product_id` 가 붙는다.
    private static func fetchPackages() async throws -> [Package] {
        let url = AppConfig.apiBaseURL.appending(path: "/api/v1/credits/packages")
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue("ios", forHTTPHeaderField: "X-Client-Platform")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        struct Envelope: Decodable { let packages: [Package] }
        return try JSONDecoder().decode(Envelope.self, from: data).packages
    }


}

extension Notification.Name {
    /// 인앱결제 지급 등으로 서버 잔액이 바뀌었다. object 는 새 잔액(Int).
    static let creditBalanceChanged = Notification.Name("dokilabs.creditBalanceChanged")
}
