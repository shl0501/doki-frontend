import Foundation

/// 통화 한 판을 '미션'으로 본다. 미션을 깨면 관계가 한 단계 오르고 다음 미션이 열린다.
///
/// 지금은 단계별 문구가 앱 안에 고정돼 있다. 서버가 미션을 내려주게 되면
/// `success(afterStage:)`와 `next(afterStage:)`만 그 값으로 바꾸면 화면은 그대로 쓴다.
enum CallMission {
    /// 한 판에 쓸 수 있는 턴. 통화 화면의 카운터와 들어가기 전 안내가 같은 값을
    /// 봐야 한다 — 한쪽만 고치면 "10턴"이라고 알려 주고 12턴을 주는 일이 생긴다.
    // 서버 app_config(game.call_turn_limit)가 원본. 서버 정산과 어긋나지 않게 한 곳만 고친다.
    static var turnLimit: Int { max(1, RemoteConfig.int("game.call_turn_limit", fallback: 10)) }

    /// 통화 중에는 서버 카탈로그에서 고른 실제 단계를 우선한다. 관계 단계는 이미
    /// 완료한 단계이므로, 시작 단계가 없는 예전 진입 경로에서만 폴백으로 쓴다.
    static func stageIndex(
        activeStage: CallStage?,
        completedRelationshipStage: Int?
    ) -> Int {
        activeStage?.index ?? completedRelationshipStage ?? 1
    }

    struct Reward {
        /// 이번 미션을 깬 결과 — 무엇이 가능해졌는지.
        let unlocked: String
        /// 다음에 할 미션. 마지막 단계면 nil.
        let next: Next?
    }

    struct Next {
        let title: String
        let icon: String
    }

    /// 이번 통화에서 이뤄야 할 목표. 명령형으로 적어 '미션'임이 드러나게 한다.
    static func objective(forStage stage: Int) -> String {
        switch stage {
        case 0, 1: return "알아가는 사이가 되어라"
        case 2: return "썸타는 사이가 되어라"
        default: return "여자친구가 되어라"
        }
    }

    /// `stage`단계를 막 통과했을 때의 보상과 다음 미션.
    static func reward(afterStage stage: Int) -> Reward {
        switch stage {
        case 0, 1:
            return Reward(
                unlocked: "함께 뮤지컬을 보러갈 수 있게 되었어요",
                next: Next(title: "뮤지컬 보러가기", icon: "theatermasks.fill")
            )
        case 2:
            return Reward(
                unlocked: "서로를 더 알아가는 사이가 되었어요",
                next: Next(title: "고백하기", icon: "heart.fill")
            )
        default:
            return Reward(unlocked: "여자친구가 되었어요", next: nil)
        }
    }
}
