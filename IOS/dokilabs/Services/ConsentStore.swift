import Foundation

/// 약관 동의 로컬 캐시. 서버가 원본이고 UserDefaults 는 오프라인 폴백만 담당한다.
enum ConsentStore {
    private static let serverVersionKey = "dokilabs.consent.serverVersion"

    /// 재동의 기준 버전. 서버(GET /api/v1/terms 의 consent_version)가 원본이고,
    /// 아직 못 받아 왔으면 1 로 본다 — 약관 개정은 서버 DB 에 새 버전 행을
    /// 추가하는 것으로 전 사용자 재동의를 트리거한다.
    static var currentVersion: Int {
        max(1, UserDefaults.standard.integer(forKey: serverVersionKey))
    }

    static func updateServerConsentVersion(_ version: Int) {
        UserDefaults.standard.set(version, forKey: serverVersionKey)
    }

    struct Record: Codable {
        let version: Int
        let agreedAt: Date?
        var marketingOptIn: Bool
        /// 기존 로컬 기록에는 키가 없다. nil은 이전 앱에서 필수 약관에 동의한 기록이다.
        var requiredTermsAgreed: Bool?
    }

    // 계정별로 저장한다. 한 기기에서 계정을 갈아타면(게스트→로그인, 계정 전환)
    // 남의 동의를 물려받으면 안 된다.
    private static func key(memberId: Int) -> String {
        "dokilabs.consent.\(memberId)"
    }

    static func record(memberId: Int) -> Record? {
        guard let data = UserDefaults.standard.data(forKey: key(memberId: memberId)) else { return nil }
        return try? JSONDecoder().decode(Record.self, from: data)
    }

    /// 필수 약관에 현재 버전으로 동의했는가.
    static func hasAgreedRequiredTerms(memberId: Int) -> Bool {
        guard let record = record(memberId: memberId) else { return false }
        return record.requiredTermsAgreed != false && record.version >= currentVersion
    }

    static func saveAgreement(memberId: Int, marketingOptIn: Bool) {
        let record = Record(
            version: currentVersion,
            agreedAt: Date(),
            marketingOptIn: marketingOptIn,
            requiredTermsAgreed: true
        )
        guard let data = try? JSONEncoder().encode(record) else { return }
        UserDefaults.standard.set(data, forKey: key(memberId: memberId))
    }

    /// 설정 화면에서 마케팅 수신만 나중에 켜고 끌 수 있게 분리해 둔다.
    static func setMarketingOptIn(memberId: Int, _ optIn: Bool) {
        guard var record = record(memberId: memberId) else { return }
        record.marketingOptIn = optIn
        guard let data = try? JSONEncoder().encode(record) else { return }
        UserDefaults.standard.set(data, forKey: key(memberId: memberId))
    }

    /// 동의가 아직 없다는 사실을 기록한다. 이미 필수 동의 기록이 있으면 건드리지 않는다.
    ///
    /// 기록을 지우기만 하면 서버가 닿지 않을 때의 폴백이 `isNewUser` 하나에 기대는데,
    /// 그 값은 프로필 저장(applyProfile)과 토큰 회전에서 false 로 바뀐다. 그러면 프로필 입력을
    /// 마치고 동의 전에 앱을 다시 켠 신규 가입자가 동의 조회 실패 한 번으로 앱에 들어간다.
    static func markPending(memberId: Int) {
        if let existing = record(memberId: memberId), existing.requiredTermsAgreed != false { return }
        let record = Record(version: 0, agreedAt: nil, marketingOptIn: false, requiredTermsAgreed: false)
        guard let data = try? JSONEncoder().encode(record) else { return }
        UserDefaults.standard.set(data, forKey: key(memberId: memberId))
    }

    /// 서버 응답을 로컬 폴백에 반영한다. nil 응답이면 서버에 기록이 없는 것이므로
    /// 이 기기에 남은 오래된 값을 '미동의' 표시로 바꾼다(지우면 폴백이 통과시킨다).
    static func applyServerResponse(memberId: Int, _ response: ConsentAPI.Response) {
        updateServerConsentVersion(response.currentVersion)
        guard let consent = response.consent else {
            clear(memberId: memberId)
            markPending(memberId: memberId)
            return
        }
        let record = Record(
            version: consent.termsVersion ?? 0,
            agreedAt: consent.requiredTermsAgreedAt,
            marketingOptIn: consent.marketingOptIn,
            requiredTermsAgreed: consent.requiredTermsAgreedAt != nil
        )
        guard let data = try? JSONEncoder().encode(record) else { return }
        UserDefaults.standard.set(data, forKey: key(memberId: memberId))
    }

    /// 회원 탈퇴 시 호출. 같은 기기에서 재가입하면 새로 동의받아야 한다.
    static func clear(memberId: Int) {
        UserDefaults.standard.removeObject(forKey: key(memberId: memberId))
    }
}
