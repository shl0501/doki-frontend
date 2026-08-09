import Foundation

/// 캐릭터와의 관계 단계. 3단계를 다 오르면 여자친구가 되고 텍스트 채팅이 열린다.
///
/// 서버가 아직 stage를 내려주지 않아 캐릭터별 임시값을 쓴다.
/// `GET /api/v1/characters/{id}`에 stage가 생기면 `index(for:)`만 그 값으로 바꾸면
/// 프로필·통화 목록이 함께 따라온다.
enum RelationshipStage {
    static let names = ["알아가는 중", "썸타는 중", "여자친구"]
    static let girlfriend = 3

    /// nil = 아직 대화 전(도전 시작 안 함).
    static func index(for characterID: String) -> Int? {
        switch characterID {
        case "3": return 3   // 유이 — 여자친구
        case "6": return 3   // 한소민 — 여자친구 (채팅 사진 기능 확인용 임시)
        case "2": return 2   // 이서연 — 썸타는 중
        default: return nil
        }
    }

    static func isGirlfriend(_ characterID: String) -> Bool {
        index(for: characterID) == girlfriend
    }

    /// 목록에서 보여줄 짧은 상태말.
    static func shortLabel(for characterID: String) -> String {
        guard let step = index(for: characterID) else { return "첫 대화 전" }
        return names[min(max(step - 1, 0), names.count - 1)]
    }
}
