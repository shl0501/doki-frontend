import Foundation
import Observation

/// GET /api/v1/terms — 약관은 DB 가 원본이다. 앱 번들의 TermsDocument.body 는
/// 서버에 못 닿았을 때(첫 실행 오프라인)만 쓰는 폴백이다.
enum TermsAPI {
    struct Response: Decodable {
        let consentVersion: Int
        // Optional during the rolling deployment so older backends remain readable.
        let locale: String?
        let jurisdiction: String?
        let documents: [Document]

        enum CodingKeys: String, CodingKey {
            case consentVersion = "consent_version"
            case locale, jurisdiction, documents
        }
    }

    struct Document: Decodable {
        let docKey: String
        let version: Int
        let locale: String?
        let jurisdiction: String?
        let title: String
        let body: String

        enum CodingKeys: String, CodingKey {
            case docKey = "doc_key"
            case version, locale, jurisdiction, title, body
        }
    }

    static func fetch() async throws -> Response {
        let base = AppConfig.apiBaseURL.appending(path: "/api/v1/terms")
        var components = URLComponents(url: base, resolvingAgainstBaseURL: false)
        components?.queryItems = [
            URLQueryItem(name: "locale", value: LocaleStore.preferred),
            URLQueryItem(name: "jurisdiction", value: "GLOBAL")
        ]
        guard let url = components?.url else { throw URLError(.badURL) }
        var request = URLRequest(url: url)
        request.timeoutInterval = 10
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(Response.self, from: data)
    }
}

/// 서버에서 받은 약관 본문 캐시. 화면들은 이쪽을 보고, 없으면 번들로 떨어진다.
///
/// 받아 온 본문은 UserDefaults 에도 남겨서 다음 실행에서 오프라인이어도
/// 마지막으로 게시된 약관을 보여 준다.
@MainActor
@Observable
final class TermsCache {
    static let shared = TermsCache()

    private(set) var bodies: [String: String]
    private(set) var locale: String

    private static let legacyBodiesKey = "dokilabs.terms.bodies"

    private static func bodiesKey(for locale: String) -> String {
        "dokilabs.terms.bodies.\(locale)"
    }

    /// 서버 doc_key → 앱 TermsDocument 매핑.
    private static let keyMap: [String: [TermsDocument]] = [
        "terms_of_service": [.termsOfService],
        "privacy_policy": [.privacyPolicy],
        "privacy_consent": [.privacyConsent],
        "marketing": [.marketing],
        // 새 4종 문서 게시 전 운영 DB의 통합 문서. 전환 기간에만 두 화면에서
        // 같은 기존 본문을 보여 주고, 새 키가 게시되면 각각의 문서가 우선한다.
        "privacy": [.privacyPolicy, .privacyConsent],
    ]

    private init() {
        let initialLocale = LocaleStore.preferred
        locale = initialLocale
        let defaults = UserDefaults.standard
        bodies = defaults.dictionary(forKey: Self.bodiesKey(for: initialLocale)) as? [String: String]
            ?? (initialLocale == "ko-KR"
                ? defaults.dictionary(forKey: Self.legacyBodiesKey) as? [String: String]
                : nil)
            ?? [:]
    }

    func body(for document: TermsDocument) -> String {
        bodies[document.rawValue] ?? document.body
    }

    /// 서버 게시본 또는 마지막 정상 캐시에 필수 문서 둘 다 있어야 동의를 저장한다.
    var requiredDocumentsReady: Bool {
        bodies[TermsDocument.termsOfService.rawValue] != nil
            && bodies[TermsDocument.privacyConsent.rawValue] != nil
    }

    /// 서버 약관을 받아 캐시를 갱신하고, 재동의 판단에 쓰는 버전도 저장한다.
    /// 실패해도 조용히 둔다 — 폴백(캐시·번들)이 있으므로 화면이 비지 않는다.
    @discardableResult
    func refresh() async -> Bool {
        let requestedLocale = LocaleStore.preferred
        activateLocale(requestedLocale)
        guard let response = try? await TermsAPI.fetch() else { return false }
        // 서버의 한국어 폴백을 영문 약관으로 오인해 표시하거나 동의받지 않는다.
        if let responseLocale = response.locale, responseLocale != requestedLocale {
            return false
        }
        var updated: [String: String] = [:]
        // 구형 통합 문서를 먼저 폴백으로 채운다.
        if let legacy = response.documents.first(where: { $0.docKey == "privacy" }) {
            updated[TermsDocument.privacyPolicy.rawValue] = legacy.body
            updated[TermsDocument.privacyConsent.rawValue] = legacy.body
        }
        for document in response.documents {
            guard document.docKey != "privacy" else { continue }
            guard let keys = Self.keyMap[document.docKey] else { continue }
            // 새 분리 문서가 게시되면 응답 순서와 관계없이 구형 폴백보다 우선한다.
            for key in keys {
                updated[key.rawValue] = document.body
            }
        }
        bodies = updated
        UserDefaults.standard.set(updated, forKey: Self.bodiesKey(for: requestedLocale))
        ConsentStore.updateServerConsentVersion(response.consentVersion)
        return requiredDocumentsReady
    }

    /// 앱 언어를 바꾸는 순간 이전 언어 본문을 지우고 새 언어 캐시로 전환한다.
    func activateLocale(_ next: String) {
        guard next != locale else { return }
        locale = next
        bodies = UserDefaults.standard.dictionary(forKey: Self.bodiesKey(for: next)) as? [String: String] ?? [:]
    }
}
