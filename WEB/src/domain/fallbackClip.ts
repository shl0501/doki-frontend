import type { CallClip, CallClips } from '../api/types'

/**
 * 서버가 이번 대사에 맞는 감정 클립을 못 골랐을 때 대신 틀 한 편.
 *
 * `followup-clip` 은 "딱 맞는 게 없다"(none)·반복 금지에 다 걸림·추론 실패·타임아웃이면 빈손으로
 * 온다. 그러면 턴 내내 대기 영상만 돌아 캐릭터가 듣고도 반응이 없는 것처럼 보였다. 한 턴에 최소
 * 한 편은 움직이게, 이 단계 세트에서 무난한 반응을 하나 고른다.
 *
 * 분류의 정본(`clip_taxonomy`)은 서버에 있다 — 여기서는 이름만 본다. 그래서 **어떤 말에도 어색하지
 * 않은 옅은 반응**(미소·끄덕·갸웃 류)을 먼저 찾고, 세트에 그런 게 없을 때만 reaction·followup 의
 * 다른 감정 클립으로 내려간다(화남·질색 같은 센 감정은 맨 마지막). 재생 구조 부품
 * (idle·speak·_talking)은 감정이 아니라 고르지 않는다.
 * 직전에 대신 튼 것은 피한다 — 같은 미소가 매 턴 반복되면 고장처럼 보인다.
 */
const GENTLE = ['smile_soft', 'soft_smile', 'smile', 'nod', 'lean_in', 'head_tilt', 'thinking']
/** 맥락 없이 틀면 오해를 사는 센 감정. 다른 게 하나도 없을 때만 고른다. */
const STRONG = ['angry', 'disgust', 'fear', 'stern', 'sad', 'cross_arms_x', 'disappointed', 'sigh', 'big_laugh', 'laugh']

const STAGE_PREFIX = /^s\d+__/
const STRUCTURAL = /^(idle|speak)|_talking$/
const VARIANT = /_(?:good|bad)(?:_\d+|_strong)?$|_\d+$/

/** 단계 접두(s2__)·진입상태(_good/_bad)·변형 번호(_2)를 뗀 이름. 서버 `base_key` 와 같은 규칙. */
export function clipBaseKey(clipKey: string): string {
  return clipKey.replace(STAGE_PREFIX, '').replace(VARIANT, '')
}

export function pickFallbackClip(
  clips: Pick<CallClips, 'reaction' | 'followup'> | null,
  options: { mood?: string | null; avoidKey?: string | null; random?: () => number } = {},
): CallClip | null {
  if (!clips) return null
  const random = options.random ?? Math.random
  const seen = new Set<string>()
  const pool: CallClip[] = []
  for (const clip of [...(clips.reaction ?? []), ...(clips.followup ?? [])]) {
    if (!clip?.url || !clip.clip_key || seen.has(clip.clip_key)) continue
    if (STRUCTURAL.test(clip.clip_key.replace(STAGE_PREFIX, ''))) continue
    seen.add(clip.clip_key)
    pool.push(clip)
  }
  if (pool.length === 0) return null

  const fresh = pool.length > 1 ? pool.filter((clip) => clip.clip_key !== options.avoidKey) : pool
  const sameMood = (list: CallClip[]) =>
    options.mood ? list.filter((clip) => (clip.mood ?? null) === options.mood) : list
  const gentle = fresh.filter((clip) => GENTLE.includes(clipBaseKey(clip.clip_key)))
  const calm = fresh.filter((clip) => !STRONG.includes(clipBaseKey(clip.clip_key)))
  // 옅은 반응 → (없으면) 센 감정이 아닌 것 → (그래도 없으면) 아무거나. 각 층에서는 지금 대기 영상과
  // 무드가 같은 쪽을 먼저 본다 — 이어 붙여도 표정이 튀지 않는다.
  for (const tier of [gentle, calm, fresh]) {
    if (tier.length === 0) continue
    const preferred = sameMood(tier)
    const final = preferred.length > 0 ? preferred : tier
    return final[Math.floor(random() * final.length)] ?? null
  }
  return null
}
