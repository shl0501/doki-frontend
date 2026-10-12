import type { CallAction, CallClips } from '../api/types'

/** 인사 자리에 올 만한 클립 키. 통화가 붙고 처음 트는 것이라 맨 먼저 받는다(iOS `greetingURLs`). */
const GREETING_KEYS = ['greet', 'wave', 'bow']

/**
 * 연결 화면에서 받을 이번 단계 영상. **순서가 곧 우선순위다**(iOS `prepareMedia`).
 *
 * 인사 → 대기 → 말하기 → 특별 행동. 감정 클립은 넣지 않는다 — 턴마다 서버가 고르므로 미리
 * 알 수 없고, 전부 받으면 수백 MB다. 잠긴 특별 행동은 누를 수 없으니 받지 않는다.
 */
export function callConnectQueue(clips: CallClips | null, actions: CallAction[]): string[] {
  const urls: string[] = []
  if (clips) {
    urls.push(
      ...clips.reaction
        .filter((clip) => GREETING_KEYS.some((key) => clip.clip_key.includes(key)))
        .map((clip) => clip.url),
    )
    const idle = clips.idle?.good?.length ? clips.idle.good : Object.values(clips.idle ?? {}).flat()
    urls.push(...idle.map((clip) => clip.url))
    urls.push(...(clips.speaking ?? []).map((clip) => clip.url))
  }
  urls.push(...actions.filter((action) => !action.locked).map((action) => action.url))
  const seen = new Set<string>()
  return urls.filter((url) => Boolean(url) && !seen.has(url) && Boolean(seen.add(url)))
}

/**
 * 연결 화면이 **다 받을 때까지 기다리는** 영상 — 통화가 붙자마자 화면에 나오는 인사와 대기 한 편.
 * 나머지(말하기·특별 행동)는 첫 대답까지 몇 초가 남으므로 통화 중 배경 줄로 받는다.
 * 이걸 다 기다리던 때는 느린 망에서 연결 화면이 10초 상한까지 섰다.
 */
export function callConnectEssentials(clips: CallClips | null): string[] {
  if (!clips) return []
  const greeting = clips.reaction
    .filter((clip) => GREETING_KEYS.some((key) => clip.clip_key.includes(key)))
    .map((clip) => clip.url)
  const idle = clips.idle?.good?.length ? clips.idle.good : Object.values(clips.idle ?? {}).flat()
  return [...greeting, idle[0]?.url ?? ''].filter((url) => url.length > 0)
}
