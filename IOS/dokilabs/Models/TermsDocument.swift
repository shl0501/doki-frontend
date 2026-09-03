import Foundation

/// 서버 DB의 doc_key와 1:1로 대응하는 법적 문서.
/// 개인정보처리방침은 공개 문서이고, 개인정보 수집·이용 동의서는 별도의 필수 동의다.
enum TermsDocument: String, CaseIterable, Identifiable {
    case termsOfService = "terms_of_service"
    case privacyPolicy = "privacy_policy"
    case privacyConsent = "privacy_consent"
    case marketing

    var id: String { rawValue }

    var title: String {
        switch self {
        case .termsOfService: "서비스 이용약관"
        case .privacyPolicy: "개인정보처리방침"
        case .privacyConsent: "개인정보 수집·이용 동의"
        case .marketing: "광고성 정보 앱 푸시 수신 동의"
        }
    }

    /// 법정정보가 들어간 서버 게시본이 원본이다. 첫 실행 오프라인에서 과거 초안이나
    /// 임의의 사업자 정보를 보여 주지 않도록 안내만 표시하고 동의 완료는 막는다.
    var body: String {
        """
        최신 \(title)을 불러오지 못했습니다.

        네트워크 연결을 확인한 뒤 다시 시도해 주세요. 법적 문서는 서버에서 게시한 최신 버전이 표시되며, 필수 문서를 불러오기 전에는 동의를 완료할 수 없습니다.
        """
    }
}

/// 실제 체크 항목. 공개용 개인정보처리방침은 체크 항목에 넣지 않는다.
struct ConsentItem: Identifiable {
    let id: String
    let title: String
    let isRequired: Bool
    let document: TermsDocument?

    static let all: [ConsentItem] = [
        ConsentItem(id: "age", title: "만 14세 이상입니다", isRequired: true, document: nil),
        ConsentItem(id: "tos", title: "서비스 이용약관 동의", isRequired: true, document: .termsOfService),
        ConsentItem(id: "privacy", title: "개인정보 수집·이용 동의", isRequired: true, document: .privacyConsent),
        ConsentItem(id: "marketing", title: "광고성 정보 앱 푸시 수신 동의", isRequired: false, document: .marketing),
    ]
}
