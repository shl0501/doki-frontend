import Foundation

/// 캐릭터와의 관계 단계. 3단계를 다 오르면 여자친구가 되고 텍스트 채팅이 열린다.
///
/// 값은 **회원마다, 캐릭터마다 다르다.** 서버가 `(member, character)` 쌍으로 들고 있고
/// (`member_character.stage`), 통화 미션을 깨면 오른다.
///
/// 예전에는 여기에 캐릭터 id 로 분기하는 `switch` 가 박혀 있었다. 그래서 누가 로그인하든
/// 같은 단계를 봤고 대화를 아무리 해도 오르지 않았다. 지금은 서버 값을 캐시해서 읽는다.
///
/// 읽기(`index(for:)`)가 동기인 이유는 이 값을 보는 곳이 22곳이고 대부분 `body` 안이라서다.
/// 화면이 뜰 때 `refresh` 로 채워 두고, 그 뒤로는 캐시에서 즉시 답한다.
@MainActor
enum RelationshipStage {
    static let names = ["알아가는 중", "썸타는 중", "여자친구"]
    static let girlfriend = 3

    /// characterID -> 서버가 준 단계(0..3). 0은 "아직 첫 미션 전"이라 nil 로 바꿔 내보낸다.
    private static var cache: [String: Int] = [:]

    /// 캐시가 바뀔 때마다 올라간다. 뷰가 `.id()` 나 `onChange` 로 물면 다시 그려진다.
    private(set) static var generation = 0

    /// nil = 아직 대화 전(도전 시작 안 함).
    static func index(for characterID: String) -> Int? {
        guard let stage = cache[characterID], stage > 0 else { return nil }
        return stage
    }

    static func isGirlfriend(_ characterID: String) -> Bool {
        index(for: characterID) == girlfriend
    }

    /// 목록에서 보여줄 짧은 상태말.
    static func shortLabel(for characterID: String) -> String {
        guard let step = index(for: characterID) else { return "첫 대화 전" }
        return names[min(max(step - 1, 0), names.count - 1)]
    }

    /// 서버가 준 값을 반영한다. 목록 응답처럼 여러 건을 한 번에 받은 경우에 쓴다.
    /// 서버 값을 반영하되 **내려가지는 않는다.**
    ///
    /// 관계는 오르기만 하는 값인데, 응답 하나가 0 이나 낮은 값을 주면 화면에서
    /// 여자친구가 남으로 돌아간다. 실제로 그랬다 — 토큰 없이 부른 프로필 조회가
    /// 비로그인으로 처리돼 0 을 내려주고, 그 0 이 캐시를 덮었다.
    ///
    /// 서버가 진짜로 단계를 낮추는 일은 없다(미러링도 올리기 전용이다). 그러니
    /// 낮은 값은 언제나 "이 응답이 내 것이 아니다"라는 뜻이다.
    static func apply(_ stages: [String: Int]) {
        var changed = false
        for (id, stage) in stages where stage > (cache[id] ?? 0) {
            cache[id] = stage
            changed = true
        }
        if changed { generation += 1 }
    }

    /// 로그아웃·계정 전환처럼 **주인이 바뀔 때만** 비운다.
    static func clear() {
        guard !cache.isEmpty else { return }
        cache.removeAll()
        generation += 1
    }

    static func apply(characterID: String, stage: Int) {
        apply([characterID: stage])
    }

    /// 대화 목록으로 한 번에 채운다. 앱을 켤 때와 MY·채팅 탭에 들어올 때 부른다.
    ///
    /// 캐릭터 목록(`/characters`)에도 같은 필드가 있지만 대화 목록이 더 작고,
    /// 단계가 0이 아닌 캐릭터는 반드시 대화방이 있으므로 이걸로 충분하다.
    static func refresh() async {
        guard let rows = try? await ConversationAPI.list() else { return }
        apply(Dictionary(uniqueKeysWithValues: rows.map { (String($0.characterId), $0.stage) }))
    }
}
