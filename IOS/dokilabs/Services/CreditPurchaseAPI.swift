import Foundation

/// 서버가 준비됐는지 구매 전에 확인하고, 거래를 구매 회원의 세션으로만 전달한다.
@MainActor
struct CreditPurchaseAPI {
    struct Session: Equatable {
        let memberID: Int?
        let accessToken: String?
        let isGuest: Bool
    }

    struct Status: Decodable {
        let enabled: Bool
        let configured: Bool
        let appAccountToken: UUID
        var canPurchase: Bool { enabled && configured }
        enum CodingKeys: String, CodingKey {
            case enabled, configured
            case appAccountToken = "app_account_token"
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

    enum Failure: Error, Equatable {
        case loginRequired
        case sessionChanged
        case invalidResponse
        case server(code: String)

        var message: String {
            switch self {
            case .loginRequired: return "회원 로그인 후 구매해 주세요."
            case .sessionChanged: return "계정이 변경됐어요. 구매한 계정으로 로그인한 뒤 다시 시도해 주세요."
            case .server(let code) where code == "PURCHASE_ACCOUNT_MISMATCH" || code == "PURCHASE_ALREADY_USED":
                return "구매한 계정으로 로그인한 뒤 다시 시도해 주세요."
            case .server(let code) where code == "IAP_NOT_CONFIGURED" || code == "IAP_DISABLED":
                return "결제 서버를 준비 중이에요. 잠시 후 다시 시도해 주세요."
            default: return "크레딧 지급을 확인하지 못했어요. 다시 시도해 주세요."
            }
        }
    }

    var baseURL: URL = AppConfig.apiBaseURL
    var transport: (URLRequest) async throws -> (Data, URLResponse) = {
        try await URLSession.shared.data(for: $0)
    }
    var session: () -> Session = {
        Session(memberID: TokenStore.member?.id, accessToken: TokenStore.accessToken, isGuest: TokenStore.isGuest)
    }
    var refresh: (String?) async -> Void = { await GuestSession.refresh(ifCurrentTokenIs: $0) }

    func status(memberID: Int) async throws -> Status {
        let data = try await send(path: "/api/v1/payments/iap/apple/status", memberID: memberID)
        return try JSONDecoder().decode(Status.self, from: data)
    }

    func grant(jws: String, memberID: Int) async throws -> Grant {
        let body = try JSONSerialization.data(withJSONObject: ["signed_transaction": jws])
        let data = try await send(path: "/api/v1/payments/iap/apple", memberID: memberID, body: body)
        let grant = try JSONDecoder().decode(Grant.self, from: data)
        guard ["granted", "already_granted"].contains(grant.status), grant.creditsGranted > 0 else {
            throw Failure.invalidResponse
        }
        return grant
    }

    private func currentSession(memberID: Int) throws -> Session {
        let current = session()
        guard !current.isGuest, current.memberID != nil, current.accessToken != nil else {
            throw Failure.loginRequired
        }
        guard current.memberID == memberID else { throw Failure.sessionChanged }
        return current
    }

    private func send(path: String, memberID: Int, body: Data? = nil, retried: Bool = false) async throws -> Data {
        let owner = try currentSession(memberID: memberID)
        var request = URLRequest(url: baseURL.appending(path: path), cachePolicy: .reloadIgnoringLocalCacheData)
        request.httpMethod = body == nil ? "GET" : "POST"
        request.httpBody = body
        request.timeoutInterval = 20
        request.setValue("no-store", forHTTPHeaderField: "Cache-Control")
        request.setValue("ios", forHTTPHeaderField: "X-Client-Platform")
        request.setValue("Bearer \(owner.accessToken!)", forHTTPHeaderField: "Authorization")
        if body != nil { request.setValue("application/json", forHTTPHeaderField: "Content-Type") }
        let (data, response) = try await transport(request)
        // 요청 중 계정이 바뀌면 이전 잔액을 새 계정에 표시하거나 새 계정으로 재전송하지 않는다.
        _ = try currentSession(memberID: memberID)
        guard let http = response as? HTTPURLResponse else { throw Failure.invalidResponse }
        if http.statusCode == 401, !retried {
            await refresh(owner.accessToken)
            _ = try currentSession(memberID: memberID)
            return try await send(path: path, memberID: memberID, body: body, retried: true)
        }
        guard (200..<300).contains(http.statusCode) else {
            struct Envelope: Decodable { struct Detail: Decodable { let code: String }; let detail: Detail }
            let code = (try? JSONDecoder().decode(Envelope.self, from: data).detail.code) ?? "HTTP_\(http.statusCode)"
            throw Failure.server(code: code)
        }
        return data
    }
}
