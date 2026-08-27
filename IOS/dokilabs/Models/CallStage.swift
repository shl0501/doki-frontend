import Foundation

/// 통화를 걸기 전에 고르는 관계 단계.
///
/// 서버는 단계마다 의상·장소가 통째로 다른 클립 세트를 한 벌씩 들고 있다
/// (`GET /call-clips?stage=N`, ADR-0015). 그래서 '어디서 만날까'는 곧 '어느 단계에서 만날까'다.
/// 별도의 장소 목록을 두지 않고 이 축 하나로 합쳤다.
struct CallStage: Identifiable, Equatable {
    /// 서버 clip stage 축과 같은 값(1부터).
    let index: Int
    let name: String
    /// 아직 못 올라간 단계. 카드는 보여 주되 통화는 막는다.
    let isUnlocked: Bool
    /// 이미 깬 단계. 관계는 되돌아가지 않으므로 다시 고를 수 없다.
    let isCleared: Bool

    /// 지금 고를 수 있는가. 열려 있고 아직 안 깬 단계, 그러니까 딱 지금 자리
    /// 하나뿐이다.
    var isPlayable: Bool { isUnlocked && !isCleared }

    var id: Int { index }

    var badge: String { "STAGE \(index)" }

    /// 바로 아래 단계 이름. 잠긴 이유를 설명할 때 쓴다.
    var previousName: String? {
        guard index >= 2, index - 2 < RelationshipStage.names.count else { return nil }
        return RelationshipStage.names[index - 2]
    }
}

extension CallStage {
    /// 이 캐릭터에게 보여 줄 단계 카드 전체. 잠긴 단계도 빠짐없이 낸다.
    static func all(for characterID: String) -> [CallStage] {
        // 첫 통화 전(nil)이어도 1단계는 열려 있어야 통화를 시작할 수 있다.
        let reached = max(RelationshipStage.index(for: characterID) ?? 1, 1)
        return RelationshipStage.names.enumerated().map { offset, name in
            let index = offset + 1
            return CallStage(
                index: index,
                name: name,
                isUnlocked: index <= reached,
                // 지금 자리(reached)까지 왔다는 건 그 앞은 다 넘겼다는 뜻이다.
                isCleared: index < reached
            )
        }
    }
}
