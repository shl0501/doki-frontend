import Foundation

/// 캐릭터마다 마지막으로 통화한 단계.
///
/// 여자친구는 단계를 고르지 않고 들어가므로 앱이 대신 뽑는데, 순수 난수로 뽑으면
/// 세트가 두세 벌뿐이라 같은 것이 연달아 나오기 쉽다. "랜덤이라면서 왜 또 이거지"로
/// 읽히므로 직전에 쓴 것만 빼고 뽑는다.
enum LastCallStage {
    private static func key(_ characterID: String) -> String { "lastCallStage.\(characterID)" }

    static func get(_ characterID: String) -> Int? {
        let v = UserDefaults.standard.integer(forKey: key(characterID))
        return v == 0 ? nil : v
    }

    static func set(_ characterID: String, stage: Int) {
        UserDefaults.standard.set(stage, forKey: key(characterID))
    }

    /// 직전 것을 뺀 나머지에서 하나. 뺐더니 남는 게 없으면(세트가 하나뿐) 그것을 쓴다.
    static func pick(_ characterID: String, from stages: [Int]) -> Int? {
        guard !stages.isEmpty else { return nil }
        let pool = stages.count > 1 ? stages.filter { $0 != get(characterID) } : stages
        let picked = (pool.isEmpty ? stages : pool).randomElement()
        if let picked { set(characterID, stage: picked) }
        return picked
    }
}
