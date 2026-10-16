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
        if LocaleStore.preferred == "hi-IN" {
            switch self {
            case .termsOfService: return "सेवा की शर्तें"
            case .privacyPolicy: return "गोपनीयता नीति"
            case .privacyConsent: return "व्यक्तिगत जानकारी के संग्रह और उपयोग की सहमति"
            case .marketing: return "प्रचार संबंधी पुश सूचनाएँ पाने की सहमति"
            }
        }
        if LocaleStore.preferred == "es-ES" {
            switch self {
            case .termsOfService: return "Términos del servicio"
            case .privacyPolicy: return "Política de privacidad"
            case .privacyConsent: return "Consentimiento para la recogida y el uso de datos personales"
            case .marketing: return "Consentimiento para recibir notificaciones promocionales"
            }
        }
        let english = LocaleStore.preferred == "en-US"
        let japanese = LocaleStore.preferred == "ja-JP"
        switch self {
        case .termsOfService: return japanese ? "利用規約" : (english ? "Terms of Service" : "서비스 이용약관")
        case .privacyPolicy: return japanese ? "プライバシーポリシー" : (english ? "Privacy Policy" : LocaleStore.text("개인정보처리방침"))
        case .privacyConsent: return japanese ? "個人情報の収集・利用への同意" : (english ? "Consent to Collection and Use of Personal Information" : "개인정보 수집·이용 동의")
        case .marketing: return japanese ? "広告・キャンペーン通知の受信同意" : (english ? "Consent to Promotional Push Notifications" : "광고성 정보 앱 푸시 수신 동의")
        }
    }

    /// 법정정보가 들어간 서버 게시본이 원본이다. 첫 실행 오프라인에서 과거 초안이나
    /// 임의의 사업자 정보를 보여 주지 않도록 안내만 표시하고 동의 완료는 막는다.
    var body: String {
        if LocaleStore.preferred == "hi-IN" {
            return """
            नवीनतम \(title) लोड नहीं हो सका।

            इंटरनेट कनेक्शन जाँचें और फिर कोशिश करें। कानूनी दस्तावेज़ों में सर्वर पर प्रकाशित नवीनतम संस्करण दिखाया जाता है। आपकी चुनी हुई भाषा में ज़रूरी दस्तावेज़ उपलब्ध होने तक सहमति पूरी नहीं की जा सकती।
            """
        }
        if LocaleStore.preferred == "es-ES" {
            return """
            No se pudo cargar la versión más reciente de \(title).

            Comprueba tu conexión e inténtalo de nuevo. Los documentos legales muestran la última versión publicada en el servidor, y no podrás completar el consentimiento hasta que los documentos obligatorios estén disponibles en el idioma que elegiste.
            """
        }
        if LocaleStore.preferred == "ja-JP" {
            return """
            最新の\(title)を読み込めませんでした。

            ネットワーク接続を確認して、もう一度お試しください。法的文書にはサーバーで公開された最新版が表示され、選択した言語の必須文書を利用できるまで同意を完了できません。
            """
        }
        if LocaleStore.preferred == "en-US" {
            return """
            We couldn't load the latest \(title).

            Check your network connection and try again. Legal documents display the latest version published by the server, and consent cannot be completed until the required documents are available in your selected language.
            """
        }
        return """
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
        ConsentItem(id: "age", title: "만 16세 이상입니다", isRequired: true, document: nil),
        ConsentItem(id: "tos", title: "서비스 이용약관 동의", isRequired: true, document: .termsOfService),
        ConsentItem(id: "privacy", title: "개인정보 수집·이용 동의", isRequired: true, document: .privacyConsent),
        ConsentItem(id: "marketing", title: "광고성 정보 앱 푸시 수신 동의", isRequired: false, document: .marketing),
    ]
}
