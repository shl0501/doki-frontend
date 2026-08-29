/**
 * 캐릭터마다 마지막으로 통화한 단계 — iOS `LastCallStage.swift` 포팅.
 *
 * 여자친구는 단계를 고르지 않고 들어가므로 앱이 대신 뽑는데, 순수 난수로 뽑으면
 * 세트가 두세 벌뿐이라 같은 것이 연달아 나오기 쉽다. "랜덤이라면서 왜 또 이거지"로
 * 읽히므로 직전에 쓴 것만 빼고 뽑는다.
 */
export const lastCallStage = {
  key(characterId: string): string {
    return `lastCallStage.${characterId}`
  },

  get(characterId: string): number | null {
    try {
      const v = Number(localStorage.getItem(this.key(characterId)) ?? 0)
      return v === 0 || Number.isNaN(v) ? null : v
    } catch {
      return null
    }
  },

  set(characterId: string, stage: number) {
    try {
      localStorage.setItem(this.key(characterId), String(stage))
    } catch {
      /* 저장 실패는 무해 — 다음 픽이 순수 난수가 될 뿐이다 */
    }
  },

  /** 직전 것을 뺀 나머지에서 하나. 뺐더니 남는 게 없으면(세트가 하나뿐) 그것을 쓴다. */
  pick(characterId: string, stages: number[]): number | null {
    if (stages.length === 0) return null
    const previous = this.get(characterId)
    const pool = stages.length > 1 ? stages.filter((s) => s !== previous) : stages
    const source = pool.length > 0 ? pool : stages
    const picked = source[Math.floor(Math.random() * source.length)]
    this.set(characterId, picked)
    return picked
  },
}
