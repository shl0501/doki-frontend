/**
 * 통화 한 판을 '미션'으로 본다. iOS `CallMission.swift` 대응.
 *
 * 지금은 단계별 문구가 앱 안에 고정돼 있다. 서버가 미션을 내려주게 되면
 * 이 두 함수만 그 값으로 바꾸면 화면은 그대로 쓴다.
 */

export interface MissionNext {
  title: string
  /** Material Symbols 이름 (iOS 의 theatermasks.fill / heart.fill 대응) */
  icon: string
}

export interface MissionReward {
  /** 이번 미션을 깬 결과 — 무엇이 가능해졌는지. */
  unlocked: string
  /** 다음에 할 미션. 마지막 단계면 null. */
  next: MissionNext | null
}

/** 이번 통화에서 이뤄야 할 목표. 명령형으로 적어 '미션'임이 드러나게 한다. */
export function missionObjective(stage: number): string {
  switch (stage) {
    case 0:
    case 1:
      return '알아가는 사이가 되어라'
    case 2:
      return '썸타는 사이가 되어라'
    default:
      return '여자친구가 되어라'
  }
}

/** `stage` 단계를 막 통과했을 때의 보상과 다음 미션. */
export function missionReward(stage: number): MissionReward {
  switch (stage) {
    case 0:
    case 1:
      return {
        unlocked: '함께 뮤지컬을 보러갈 수 있게 되었어요',
        next: { title: '뮤지컬 보러가기', icon: 'theater_comedy' },
      }
    case 2:
      return {
        unlocked: '서로를 더 알아가는 사이가 되었어요',
        next: { title: '고백하기', icon: 'favorite' },
      }
    default:
      return { unlocked: '여자친구가 되었어요', next: null }
  }
}
