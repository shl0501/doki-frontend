import Foundation

/// 약관 동의 기록. 지금은 기기(UserDefaults)에만 저장하고, 백엔드 동의 API 가
/// 생기면 record(...) 안에서 서버 전송을 추가한다.
enum ConsentStore {
    /// 약관 문구가 바뀌어 재동의가 필요해지면 이 값을 올린다.
    static let currentVersion = 1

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
