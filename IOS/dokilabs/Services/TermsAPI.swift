import Foundation
import Observation

/// GET /api/v1/terms — 약관은 DB 가 원본이다. 앱 번들의 TermsDocument.body 는
/// 서버에 못 닿았을 때(첫 실행 오프라인)만 쓰는 폴백이다.
enum TermsAPI {
    struct Response: Decodable {
        let consentVersion: Int
        let documents: [Document]

        enum CodingKeys: String, CodingKey {
            case consentVersion = "consent_version"
            case documents
        }
    }

    struct Document: Decodable {
        let docKey: String
        let version: Int
        let title: String
        let body: String

        enum CodingKeys: String, CodingKey {
            case docKey = "doc_key"
            case version, title, body
        }
    }

    static func fetch() async throws -> Response {
        let url = AppConfig.apiBaseURL.appending(path: "/api/v1/terms")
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

    private static let bodiesKey = "dokilabs.terms.bodies"

    /// 서버 doc_key → 앱 TermsDocument 매핑.
    private static let keyMap: [String: TermsDocument] = [
        "terms_of_service": .termsOfService,
        "privacy_policy": .privacyPolicy,
        "privacy_consent": .privacyConsent,
        "marketing": .marketing,
    ]

    private init() {
        bodies = UserDefaults.standard.dictionary(forKey: Self.bodiesKey) as? [String: String] ?? [:]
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
    func refresh() async {
        guard let response = try? await TermsAPI.fetch() else { return }
        var updated: [String: String] = [:]
        for document in response.documents {
            guard let key = Self.keyMap[document.docKey] else { continue }
            updated[key.rawValue] = document.body
        }
        bodies = updated
        UserDefaults.standard.set(updated, forKey: Self.bodiesKey)
        ConsentStore.updateServerConsentVersion(response.consentVersion)
    }
}
