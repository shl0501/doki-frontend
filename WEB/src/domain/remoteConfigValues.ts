/**
 * 서버 app_config 문자열을 화면이 쓰는 값으로 바꾸는 순수 함수 모음.
 *
 * 스토어(zustand)를 import 하지 않는다 — 도메인 테스트(`node --test`)가 그대로 부를 수 있게,
 * 원시 문자열을 받아 값을 돌려준다. 값이 없거나 깨졌으면 **오늘의 하드코딩 값**(폴백)으로 돈다.
 * 스토어 쪽 훅/게터는 `stores/remoteConfigStore.ts` 가 이 함수들을 감싼다.
 */

/** 여자친구 단계 번호 (`game.girlfriend_stage`, RelationshipStage.girlfriend) */
export const GIRLFRIEND_STAGE_FALLBACK = 3

/** 탐색 노출 순서 (`explore.preferred_order`) — 이서연(2) → 이하은(5) → 서지안(8) (SwipeView.preferredOrder) */
export const EXPLORE_PREFERRED_ORDER_FALLBACK: readonly number[] = [2, 5, 8]

/** 크레딧 유효기간·청약철회 기간 (`credit.paid_expire_months` / `payment.self_cancel_days`) */
export const CREDIT_EXPIRE_MONTHS_FALLBACK = 12
export const SELF_CANCEL_DAYS_FALLBACK = 7

function positiveInt(raw: string | undefined | null): number | null {
  if (raw === undefined || raw === null) return null
  const trimmed = raw.trim()
  if (!/^\d+$/.test(trimmed)) return null
  const value = Number.parseInt(trimmed, 10)
  return Number.isFinite(value) && value > 0 ? value : null
}

/** "3" → 3. 0·음수·숫자 아님은 폴백(여자친구 단계가 0 이면 모두가 여자친구가 된다). */
export function parseGirlfriendStage(raw: string | undefined | null): number {
  return positiveInt(raw) ?? GIRLFRIEND_STAGE_FALLBACK
}

/** "2,5,8" → [2,5,8]. 깨진 항목은 건너뛰고, 하나도 안 남으면 폴백. */
export function parseExplorePreferredOrder(raw: string | undefined | null): number[] {
  if (!raw) return [...EXPLORE_PREFERRED_ORDER_FALLBACK]
  const ids: number[] = []
  for (const part of raw.split(',')) {
    const id = positiveInt(part)
    if (id !== null && !ids.includes(id)) ids.push(id)
  }
  return ids.length > 0 ? ids : [...EXPLORE_PREFERRED_ORDER_FALLBACK]
}

/* ---------------------------- voice.gate.web ---------------------------- */

/**
 * 발화 게이트 판정값. RMS 는 브라우저 float(-1...1) 기준이다.
 * 서버 `voice.gate.web` 은 iOS `voice.gate` 와 같은 모양(int16 RMS)이라 32767 로 나눠 옮긴다.
 * 웹 판정값은 앱과 달라서 키를 따로 둔다(`voice.gate` 는 앱 전용).
 */
export interface VoiceGateConfig {
  openRms: number
  openRmsWhileCharacterSpeaks: number
  silenceToCloseMs: number
  minSpeechMs: number
  maxSpeechMs: number
  noiseFloorRms: number
}

const INT16_MAX = 32767

function positiveNumber(value: unknown): number | null {
  return typeof value === 'number' && Number.isFinite(value) && value > 0 ? value : null
}

/**
 * `{"open_level":380,"open_level_speaking":1800,"silence_close_ms":1000,...}` → VoiceGateConfig.
 * 빠졌거나 잘못된 필드만 폴백으로 채운다.
 */
export function parseVoiceGateConfig(raw: string | undefined | null, fallback: VoiceGateConfig): VoiceGateConfig {
  if (!raw) return { ...fallback }
  let parsed: unknown
  try {
    parsed = JSON.parse(raw)
  } catch {
    return { ...fallback }
  }
  if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) return { ...fallback }
  const source = parsed as Record<string, unknown>
  const level = (key: string) => {
    const value = positiveNumber(source[key])
    return value === null ? null : value / INT16_MAX
  }
  return {
    openRms: level('open_level') ?? fallback.openRms,
    openRmsWhileCharacterSpeaks: level('open_level_speaking') ?? fallback.openRmsWhileCharacterSpeaks,
    silenceToCloseMs: positiveNumber(source.silence_close_ms) ?? fallback.silenceToCloseMs,
    minSpeechMs: positiveNumber(source.min_speech_ms) ?? fallback.minSpeechMs,
    maxSpeechMs: positiveNumber(source.max_speech_ms) ?? fallback.maxSpeechMs,
    noiseFloorRms: level('noise_floor') ?? fallback.noiseFloorRms,
  }
}

/* --------------------------- action.categories --------------------------- */

/** 화면에 그대로 찍는 행동 탭 하나 — 이미 현재 언어로 풀린 문구다. */
export interface ResolvedActionCategory {
  id: string
  title: string
  description: string
}

function localizedText(value: unknown, language: string): string | null {
  if (typeof value === 'string') return value.trim() || null
  if (!value || typeof value !== 'object' || Array.isArray(value)) return null
  const table = value as Record<string, unknown>
  for (const key of [language, 'ko']) {
    const text = table[key]
    if (typeof text === 'string' && text.trim()) return text.trim()
  }
  return null
}

/**
 * `action.categories` JSON 배열(표시 순서) → 현재 언어의 탭 목록. 언어 문구가 없으면 ko.
 * id·제목이 없는 항목과 중복 id 는 건너뛴다. 쓸 만한 항목이 하나도 없으면 `null` — 호출부가 내장 목록으로 돈다.
 *
 * `locale` 은 `ko-KR` 처럼 와도 되고 `ko` 처럼 와도 된다.
 */
export function parseActionCategories(raw: string | undefined | null, locale: string): ResolvedActionCategory[] | null {
  if (!raw) return null
  let parsed: unknown
  try {
    parsed = JSON.parse(raw)
  } catch {
    return null
  }
  if (!Array.isArray(parsed)) return null
  const language = locale.slice(0, 2).toLowerCase()
  const out: ResolvedActionCategory[] = []
  for (const entry of parsed) {
    if (!entry || typeof entry !== 'object') continue
    const item = entry as Record<string, unknown>
    const id = typeof item.id === 'string' ? item.id.trim().toLowerCase() : ''
    if (!id || out.some((option) => option.id === id)) continue
    const title = localizedText(item.title, language)
    if (!title) continue
    out.push({ id, title, description: localizedText(item.description, language) ?? '' })
  }
  return out.length > 0 ? out : null
}
