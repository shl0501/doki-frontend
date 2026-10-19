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

/**
 * 통화 영상 배속 (`call.video_rate`) — 캐릭터마다 영상 템포가 달라 원격으로 맞춘다.
 *
 * 값은 JSON 문자열 `{"default": 1.25, "characters": {"12": 1.1, "12:2": 1.3}}`(둘 다 선택). 키는 캐릭터 id 이거나
 * `캐릭터id:단계` — 단계 값이 캐릭터 값을 이긴다(단계마다 의상·장소가 달라 템포도 다르다). 0.5~2 밖이거나 숫자가 아니면
 * 그 항목은 없는 것으로 본다. iOS·Android 도 같은 키·같은 규칙이다. 조절 화면: `/dev/video-rate`.
 */
export const CALL_VIDEO_RATE_KEY = 'call.video_rate'
export const CALL_VIDEO_RATE_MIN = 0.5
export const CALL_VIDEO_RATE_MAX = 2

export interface CallVideoRates {
  default: number | null
  characters: Record<string, number>
}

const validRate = (value: unknown): number | null =>
  typeof value === 'number' && Number.isFinite(value) && value >= CALL_VIDEO_RATE_MIN && value <= CALL_VIDEO_RATE_MAX ? value : null

export function parseCallVideoRates(raw: string | undefined): CallVideoRates {
  const empty: CallVideoRates = { default: null, characters: {} }
  if (!raw) return empty
  try {
    const value = JSON.parse(raw) as { default?: unknown; characters?: unknown }
    if (!value || typeof value !== 'object') return empty
    const characters: Record<string, number> = {}
    if (value.characters && typeof value.characters === 'object') {
      for (const [id, rate] of Object.entries(value.characters as Record<string, unknown>)) {
        const valid = validRate(rate)
        if (valid !== null) characters[id] = valid
      }
    }
    return { default: validRate(value.default), characters }
  } catch {
    return empty
  }
}

/** `characters` 맵의 키 — 단계를 주면 `id:단계`. */
export const callVideoRateKey = (characterId: number, stage?: number | null) =>
  stage ? `${characterId}:${stage}` : String(characterId)

/** 이 캐릭터(·단계)의 통화 영상 배속. 단계 값 → 캐릭터 값 → default → 앱 내장값 순. */
export function resolveCallVideoRate(raw: string | undefined, characterId: number, stage: number | null | undefined, fallback: number): number {
  const rates = parseCallVideoRates(raw)
  return (stage ? rates.characters[callVideoRateKey(characterId, stage)] : undefined)
    ?? rates.characters[String(characterId)] ?? rates.default ?? fallback
}
