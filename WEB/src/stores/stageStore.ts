import { create } from 'zustand'
import { conversationApi } from '../api/conversationApi'
import { stageShortLabel } from '../domain/callStage'
import { useGirlfriendStage } from './remoteConfigStore'

/**
 * 캐릭터와의 관계 단계. iOS `RelationshipStage.swift`(전역 캐시) 대응.
 *
 * 값은 **회원마다, 캐릭터마다 다르다.** 서버가 `(member, character)` 쌍으로 들고 있고
 * 통화 미션을 깨면 오른다. 이 값을 보는 곳이 스무 곳 넘고 대부분 렌더 도중이라,
 * 화면이 뜰 때 `refresh` 로 채워 두고 그 뒤로는 캐시에서 즉시 읽는다.
 */
interface StageState {
  /** characterId(문자열) -> 서버가 준 단계(0..3). 0 은 "아직 첫 미션 전"이다. */
  stages: Record<string, number>
  /**
   * 서버가 준 값을 반영한다. **max 병합**이다 —
   * 어떤 이유로든 0 이나 낮은 값이 오면 이미 아는 단계를 지우기보다 놔두는 쪽이 안전하다.
   */
  apply: (stages: Record<string, number>) => void
  applyOne: (characterId: string, stage: number) => void
  /** 대화 목록으로 한 번에 채운다. 앱을 켤 때와 채팅·MY 탭에 들어올 때 부른다. */
  refresh: () => Promise<void>
  /**
   * 주인이 바뀌면 비운다(iOS TokenStore.save 의 `RelationshipStage.clear()`). 안 그러면
   * 새 계정이 이전 사람의 단계를 그대로 물려받아 여자친구로 보인다.
   */
  clear: () => void
}

export const useStageStore = create<StageState>((set, get) => ({
  stages: {},

  apply: (incoming) => {
    const current = get().stages
    let changed = false
    const next = { ...current }
    for (const [id, stage] of Object.entries(incoming)) {
      const known = current[id] ?? 0
      if (stage > known) {
        next[id] = stage
        changed = true
      }
    }
    if (changed) set({ stages: next })
  },

  applyOne: (characterId, stage) => {
    get().apply({ [characterId]: stage })
  },

  refresh: async () => {
    try {
      const rows = await conversationApi.list()
      const map: Record<string, number> = {}
      for (const row of rows) map[String(row.character_id)] = row.stage
      get().apply(map)
    } catch {
      // 목록을 못 받으면 캐시를 그대로 둔다. 지우면 잠금이 잘못 걸린다.
    }
  },

  clear: () => set({ stages: {} }),
}))

/* ---------------------------- 셀렉터 ---------------------------- */

/** null = 아직 대화 전(도전 시작 안 함). iOS `index(for:)` 와 같은 의미다. */
export function stageOf(stages: Record<string, number>, characterId: string): number | null {
  const stage = stages[characterId]
  return stage !== undefined && stage > 0 ? stage : null
}

export function useStageOf(characterId: string): number | null {
  return useStageStore((state) => {
    const stage = state.stages[characterId]
    return stage !== undefined && stage > 0 ? stage : null
  })
}

export function useIsGirlfriend(characterId: string): boolean {
  const girlfriendStage = useGirlfriendStage()
  return useStageStore((state) => state.stages[characterId] === girlfriendStage)
}

export function useStageLabel(characterId: string): string {
  return useStageStore((state) => {
    const stage = state.stages[characterId]
    return stageShortLabel(stage !== undefined && stage > 0 ? stage : null)
  })
}
