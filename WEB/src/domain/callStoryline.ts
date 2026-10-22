import { missionObjective } from './callMission'
import type { Translate } from '../i18n/locale.ts'

/**
 * 단계 카드를 눌렀을 때 펼쳐지는 이야기. iOS `CallStoryline.swift` 대응.
 *
 * 카드가 트는 클립은 '어떻게 생겼는지'만 보여준다. 정작 통화를 걸기 전에 알아야 하는 건
 * '지금 우리가 무슨 사이고, 이 통화가 어디서 이어지는가'다. 그걸 카드 앞면에 다 적으면
 * 클립을 덮어 버리니, 누른 사람에게만 펼친다.
 *
 * 서버가 캐릭터별 스토리를 내려주게 되면 `callStoryline` 만 그 값으로 바꾸면 된다.
 */
export interface CallStoryline {
  /** 이 단계를 한 줄로 요약한 상황. 시트에서 가장 크게 읽힌다. */
  logline: string
  /** 만나는 곳. */
  place: string
  /** 만나는 때. */
  time: string
  /** 이야기의 흐름. 지금까지 무슨 일이 있었고 이번 통화에서 무엇을 해야 하는지 순서대로. */
  beats: string[]
  /** 미션 문구와 같은 곳에서 가져와 두 화면이 어긋나지 않게 한다. */
  objective: string
}

/**
 * `t` 로 화면 언어 문장을 만든다. 이름이 들어가는 문장은 `{name}`(한국어는 `{name|은|는}` 같은
 * 조사 토큰) 자리표시자를 가진 키를 `t(key, { name })` 으로 번역한다.
 */
export function callStoryline(
  stageIndex: number,
  characterName: string,
  t: Translate,
): CallStoryline {
  const name = { name: characterName }
  switch (stageIndex) {
    case 1:
      return {
        logline: t('call.storyline.stage1Logline'),
        place: t('call.storyline.stage1Place'),
        time: t('call.storyline.stage1Time'),
        beats: [
          t('call.storyline.stage1Beat1', name),
          t('call.storyline.stage1Beat2', name),
          t('call.storyline.stage1Beat3'),
        ],
        objective: t(missionObjective(1)),
      }
    case 2:
      return {
        logline: t('call.storyline.stage2Logline'),
        place: t('call.storyline.stage2Place'),
        time: t('call.storyline.stage2Time'),
        beats: [
          t('call.storyline.stage2Beat1'),
          t('call.storyline.stage2Beat2', name),
          t('call.storyline.stage2Beat3'),
        ],
        objective: t(missionObjective(2)),
      }
    default:
      return {
        logline: t('call.storyline.stage3Logline'),
        place: t('call.storyline.stage3Place'),
        time: t('call.storyline.stage3Time'),
        beats: [
          t('call.storyline.stage3Beat1', name),
          t('call.storyline.stage3Beat2', name),
          t('call.storyline.stage3Beat3'),
        ],
        objective: t(missionObjective(stageIndex)),
      }
  }
}
