import Foundation

/// 단계 카드를 눌렀을 때 펼쳐지는 이야기.
///
/// 카드가 트는 클립은 '어떻게 생겼는지'만 보여준다. 정작 통화를 걸기 전에 알아야 하는 건
/// '지금 우리가 무슨 사이고, 이 통화가 어디서 이어지는가'다. 그걸 카드 앞면에 다 적으면
/// 클립을 덮어 버리니, 누른 사람에게만 펼친다.
///
/// 지금은 단계별 문구가 앱 안에 고정돼 있다(`CallMission`과 같은 처지다).
/// 서버가 캐릭터별 스토리를 내려주게 되면 `of(stage:characterName:)`만 그 값으로 바꾸면 된다.
struct CallStoryline {
    /// 이 단계를 한 줄로 요약한 상황. 시트에서 가장 크게 읽힌다.
    let logline: String
    /// 만나는 곳.
    let place: String
    /// 만나는 때.
    let time: String
    /// 이야기의 흐름. 지금까지 무슨 일이 있었고 이번 통화에서 무엇을 해야 하는지 순서대로.
    let beats: [String]

    /// 이번 통화에서 이뤄야 할 목표. 미션 문구와 같은 곳에서 가져와 두 화면이 어긋나지 않게 한다.
    var objective: String { CallMission.objective(forStage: stageIndex) }

    private let stageIndex: Int

    private init(stageIndex: Int, logline: String, place: String, time: String, beats: [String]) {
        self.stageIndex = stageIndex
        self.logline = logline
        self.place = place
        self.time = time
        self.beats = beats
    }

    static func of(stage: CallStage, characterName name: String) -> CallStoryline {
        switch stage.index {
        case 1:
            return CallStoryline(
                stageIndex: 1,
                logline: LocaleStore.text("소개로 오늘 처음 만난 사이. 아직 서로를 하나도 모른다."),
                place: LocaleStore.text("약속 장소 앞 카페"),
                time: LocaleStore.text("토요일 오후"),
                beats: [
                    LocaleStore.text("친구 소개로 {name}의 얼굴을 오늘 처음 봤어요").replacingOccurrences(of: "{name}", with: "\(name)"),
                    LocaleStore.text("{name}는 당신을 뭐라고 불러야 할지도 아직 몰라요").replacingOccurrences(of: "{name}", with: "\(name)"),
                    LocaleStore.text("이름·취미·좋아하는 것부터 하나씩 물어보세요")
                ]
            )
        case 2:
            return CallStoryline(
                stageIndex: 2,
                logline: LocaleStore.text("먼저 연락하는 쪽이 누구인지, 둘 다 세고 있다."),
                place: LocaleStore.text("각자 집으로 가는 퇴근길"),
                time: LocaleStore.text("평일 밤"),
                beats: [
                    LocaleStore.text("몇 번 더 만난 뒤로 연락이 매일 이어지고 있어요"),
                    LocaleStore.text("{name}도 마음이 있는 것 같은데 티는 안 내요").replacingOccurrences(of: "{name}", with: "\(name)"),
                    LocaleStore.text("떠보지만 말고 오늘은 마음을 한 번 드러내 보세요")
                ]
            )
        default:
            return CallStoryline(
                stageIndex: stage.index,
                logline: LocaleStore.text("마음은 서로 안다. 이제 남은 건 말로 하는 일뿐."),
                place: LocaleStore.text("둘이 자주 걷던 강변"),
                time: LocaleStore.text("고백하기로 마음먹은 밤"),
                beats: [
                    LocaleStore.text("이제 {name}와 하루에 몇 번씩 통화하는 사이가 됐어요").replacingOccurrences(of: "{name}", with: "\(name)"),
                    LocaleStore.text("{name}도 오늘 무슨 말이 나올지 눈치채고 있어요").replacingOccurrences(of: "{name}", with: "\(name)"),
                    LocaleStore.text("돌려 말하지 말고 제대로 고백하세요")
                ]
            )
        }
    }
}
