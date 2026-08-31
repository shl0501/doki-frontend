import Foundation

/// 약관 동의 기록. 지금은 기기(UserDefaults)에만 저장하고, 백엔드 동의 API 가
/// 생기면 record(...) 안에서 서버 전송을 추가한다.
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
        let agreedAt: Date
        var marketingOptIn: Bool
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
        return record.version >= currentVersion
    }

    static func saveAgreement(memberId: Int, marketingOptIn: Bool) {
        let record = Record(version: currentVersion, agreedAt: Date(), marketingOptIn: marketingOptIn)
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

    /// 회원 탈퇴 시 호출. 같은 기기에서 재가입하면 새로 동의받아야 한다.
    static func clear(memberId: Int) {
        UserDefaults.standard.removeObject(forKey: key(memberId: memberId))
    }
}
