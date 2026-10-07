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
        case failed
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
    private var inFlight: Set<UInt64> = []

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
        for await result in Transaction.unfinished {
            await handle(result)
        }
    }

    // MARK: - 상품

    func loadProducts() async {
        guard AppConfig.creditPurchaseEnabled else {
            items = []
            loadFailed = false
            return
        }
        guard !isLoading, purchasingProductID == nil else { return }
        loadFailed = false
        isLoading = true
        defer { isLoading = false }
        do {
            let packages = try await Self.fetchPackages()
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
        }
    }

    // MARK: - 구매

    func purchase(_ item: Item) async -> Outcome {
        guard AppConfig.creditPurchaseEnabled else { return .failed }
        guard purchasingProductID == nil else { return .failed }
        purchasingProductID = item.product.id
        defer { purchasingProductID = nil }

        let result: Product.PurchaseResult
        do {
            // 회원 UUID 가 아직 없어(회원 id 는 정수) appAccountToken 은 싣지 않는다.
            // 서버는 Authorization 의 회원에게 지급한다.
            result = try await item.product.purchase()
        } catch {
            AppTrace.record(error, context: "인앱결제")
            return .failed
        }

        switch result {
        case .success(let verification):
            guard case .verified(let transaction) = verification else {
                // 서명 검증 실패. 지급도 finish 도 하지 않는다.
                return .failed
            }
            if let balance = await deliver(transaction, jws: verification.jwsRepresentation) {
                return .granted(balance: balance)
            }
            return .failed
        case .userCancelled:
            return .cancelled
        case .pending:
            return .pending
        @unknown default:
            return .failed
        }
    }

    // MARK: - 서버 지급

    private func handle(_ result: VerificationResult<Transaction>) async {
        guard case .verified(let transaction) = result else { return }
        _ = await deliver(transaction, jws: result.jwsRepresentation)
    }

    /// 서버에 거래를 보내고, 지급이 확인되면 `finish()` 한다. 지급 후 잔액을 돌려준다.
    private func deliver(_ transaction: Transaction, jws: String) async -> Int? {
        // 환불·취소된 거래는 지급하지 않는다. 남겨 두면 매번 다시 보이므로 끝낸다.
        if transaction.revocationDate != nil {
            await transaction.finish()
            return nil
        }
        // 게스트·로그아웃 상태에서 보내면 엉뚱한 계정에 지급될 수 있다. 로그인 뒤 다시 보낸다.
        guard !TokenStore.isGuest, TokenStore.accessToken != nil else { return nil }
        guard !inFlight.contains(transaction.id) else { return nil }
        inFlight.insert(transaction.id)
        defer { inFlight.remove(transaction.id) }

        do {
            let grant = try await Self.postAppleTransaction(jws)
            await transaction.finish()
            lastKnownBalance = grant.balance
            NotificationCenter.default.post(name: .creditBalanceChanged, object: grant.balance)
            return grant.balance
        } catch {
            // finish 하지 않는다 — 다음 실행 때 unfinished 로 다시 보낸다.
            AppTrace.record(error, context: "인앱결제 지급")
            return nil
        }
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

    struct Grant: Decodable {
        let status: String
        let creditsGranted: Int
        let balance: Int

        enum CodingKeys: String, CodingKey {
            case status, balance
            case creditsGranted = "credits_granted"
        }
    }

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

    /// POST /api/v1/payments/iap/apple. 401 이면 토큰을 한 번 갱신하고 다시 보낸다.
    private static func postAppleTransaction(_ jws: String, retried: Bool = false) async throws -> Grant {
        let url = AppConfig.apiBaseURL.appending(path: "/api/v1/payments/iap/apple")
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("ios", forHTTPHeaderField: "X-Client-Platform")
        let token = TokenStore.accessToken
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
        request.httpBody = try JSONSerialization.data(withJSONObject: ["signed_transaction": jws])

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        if http.statusCode == 401, !retried {
            await GuestSession.refresh(ifCurrentTokenIs: token)
            return try await postAppleTransaction(jws, retried: true)
        }
        guard (200..<300).contains(http.statusCode) else { throw URLError(.badServerResponse) }
        let grant = try JSONDecoder().decode(Grant.self, from: data)
        guard grant.status == "granted" || grant.status == "already_granted" else {
            throw URLError(.badServerResponse)
        }
        return grant
    }
}

extension Notification.Name {
    /// 인앱결제 지급 등으로 서버 잔액이 바뀌었다. object 는 새 잔액(Int).
    static let creditBalanceChanged = Notification.Name("dokilabs.creditBalanceChanged")
}
