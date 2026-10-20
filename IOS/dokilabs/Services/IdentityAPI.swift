import Foundation

/// 휴대폰 본인인증(KCP) 상태 조회와 앱 안 인증의 서버 호출.
///
/// 인증창은 앱 안 WKWebView(`IdentityVerificationSheet`)에 뜬다. 서버가 내리는 페이지
/// (`/api/v1/identity/app-verify`)는 토큰을 모르고, 동의 기록과 결과 확정은 앱이 자기 토큰으로
/// 여기서 부른다. 성인 여부는 서버가 포트원에 직접 물어 정한다 — 앱이 보내는 것은 인증 건 id 뿐이다.
enum IdentityAPI {
    struct Status: Decodable {
        let verified: Bool
        let isAdult: Bool

        enum CodingKeys: String, CodingKey {
            case verified
            case isAdult = "is_adult"
        }
    }

    /// `POST /identity/verify` 의 응답.
    struct Confirmation: Decodable {
        let verified: Bool
        let isAdult: Bool
        let preregisterBonusCredits: Int?

        enum CodingKeys: String, CodingKey {
            case verified
            case isAdult = "is_adult"
            case preregisterBonusCredits = "preregister_bonus_credits"
        }
    }

    struct Failure: Error, Equatable {
        let status: Int
        let detail: String?

        /// 사용자에게 보일 말. 서버 문구가 있으면 그것을, 없으면 상태로 고른다.
        var message: String {
            switch status {
            case 409: return LocaleStore.text("이미 다른 계정에서 사용된 인증이에요.")
            case 401: return LocaleStore.text("로그인이 풀렸어요. 다시 로그인한 뒤 시도해 주세요.")
            case 503: return LocaleStore.text("지금은 본인인증을 할 수 없어요. 잠시 후 다시 시도해 주세요.")
            case 400:
                if let detail, !detail.isEmpty, !detail.contains("완료되지 않았") { return detail }
                return LocaleStore.text("본인인증이 완료되지 않았어요. 다시 시도해 주세요.")
            default: return LocaleStore.text("본인인증 결과를 확인하지 못했어요. 잠시 후 다시 시도해 주세요.")
            }
        }
    }

    static func me() async throws -> Status {
        let url = AppConfig.apiBaseURL.appending(path: "/api/v1/identity/me")
        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.cachePolicy = .reloadIgnoringLocalCacheData
        if let token = TokenStore.accessToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(Status.self, from: data)
    }

    /// 본인확인 개인정보 수집·이용 동의를 그 인증 건 id 에 묶어 남긴다. 인증창을 띄우기 **전에** 부른다.
    /// 동의는 인증이 아니다.
    static func recordConsent(identityVerificationID: String) async throws {
        _ = try await post(
            path: "/api/v1/members/me/consent/actions",
            body: [
                "action": "identity_verification",
                "request_id": identityVerificationID,
                "source": "ios",
                // 동의 화면(서버 페이지)은 국내 KCP 문서 하나만 보여 준다.
                "locale": "ko-KR",
                "jurisdiction": "KR",
            ],
            timeout: 15
        )
    }

    /// KCP 창이 끝난 뒤 인증 건을 서버에 확정한다.
    static func verify(identityVerificationID: String) async throws -> Confirmation {
        let data = try await post(
            path: "/api/v1/identity/verify",
            body: ["identity_verification_id": identityVerificationID],
            timeout: 30
        )
        return try JSONDecoder().decode(Confirmation.self, from: data)
    }

    private static func post(path: String, body: [String: Any], timeout: TimeInterval) async throws -> Data {
        var request = URLRequest(url: AppConfig.apiBaseURL.appending(path: path))
        request.httpMethod = "POST"
        request.timeoutInterval = timeout
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token = TokenStore.accessToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        guard (200..<300).contains(http.statusCode) else {
            let detail = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["detail"] as? String
            throw Failure(status: http.statusCode, detail: detail)
        }
        return data
    }
}

/// 앱 안 본인인증의 주소 규칙. Android `IdentityVerificationRoute` 와 같다.
///
///     /app-verify/consent?identityVerificationId=…   동의 체크 후 "인증" → 동의 기록 → ?start=<id> 로 다시 연다
///     /app-verify/done?identityVerificationId=…&code=…   KCP 창이 끝남 → POST /identity/verify
enum IdentityVerificationRoute: Equatable {
    /// WebView 가 그대로 연다(서버 페이지·포트원·KCP 화면).
    case load
    case consent(id: String)
    /// `code` 가 있으면 끝나지 않은 것이다(취소·실패·채널 없음).
    case done(id: String?, code: String?, message: String?)
    /// PASS·통신사·카드사 앱 스킴. WebView 밖으로 넘긴다.
    case external(URL)

    static let pagePath = "/api/v1/identity/app-verify"
    static let consentPath = pagePath + "/consent"
    static let donePath = pagePath + "/done"

    static func pageURL(apiBase: URL = AppConfig.apiBaseURL) -> URL {
        var parts = URLComponents(url: apiBase, resolvingAgainstBaseURL: false)!
        parts.path = pagePath
        parts.query = nil
        return parts.url!
    }

    static func startURL(id: String, apiBase: URL = AppConfig.apiBaseURL) -> URL {
        var parts = URLComponents(url: pageURL(apiBase: apiBase), resolvingAgainstBaseURL: false)!
        parts.queryItems = [URLQueryItem(name: "start", value: id)]
        return parts.url!
    }

    /// KCP 제약: 영문·숫자만, 40자 이하. 서버 페이지가 만드는 모양은 `identity` + 32 hex.
    static func isValidID(_ id: String?) -> Bool {
        guard let id, (8...40).contains(id.count) else { return false }
        return id.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) }
    }

    /// WebView 가 스스로 다루는 스킴. 밖으로 넘기면 빈 화면만 남는다.
    private static let webViewSchemes: Set<String> = ["about", "javascript", "data", "blob", "file"]

    static func classify(_ url: URL, apiBase: URL = AppConfig.apiBaseURL) -> IdentityVerificationRoute {
        let scheme = url.scheme?.lowercased() ?? ""
        if webViewSchemes.contains(scheme) { return .load }
        guard scheme == "http" || scheme == "https" else { return .external(url) }
        guard sameOrigin(url, apiBase) else { return .load }
        let query = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func value(_ name: String) -> String? {
            query.first(where: { $0.name == name })?.value.flatMap { $0.isEmpty ? nil : $0 }
        }
        var path = url.path
        while path.count > 1, path.hasSuffix("/") { path.removeLast() }
        switch path {
        case consentPath:
            let id = value("identityVerificationId")
            return isValidID(id) ? .consent(id: id!) : .done(id: nil, code: "INVALID_ID", message: nil)
        case donePath:
            let id = value("identityVerificationId")
            return .done(id: isValidID(id) ? id : nil, code: value("code"), message: value("message"))
        default:
            return .load
        }
    }

    private static func sameOrigin(_ url: URL, _ base: URL) -> Bool {
        guard let host = url.host?.lowercased(), host == base.host?.lowercased() else { return false }
        return effectivePort(url) == effectivePort(base)
    }

    private static func effectivePort(_ url: URL) -> Int {
        url.port ?? (url.scheme?.lowercased() == "https" ? 443 : 80)
    }
}
