/**
 * 무료 크레딧 충전소(오퍼월). 광고 네트워크의 미션 페이지를 앱 안에서 열고, 미션을 마치면
 * 네트워크가 서버로 콜백해 크레딧이 지급된다 — 웹은 페이지를 열고 돌아왔을 때 잔액을 다시 읽을 뿐이다.
 *
 * 켜고 끄는 것은 서버다. `GET /offerwall/providers` 가 빈 목록이면 기능이 꺼진 것이고, 화면에
 * 아무것도 그리지 않는다. 구버전 서버(404)·네트워크 오류·형식 오류도 전부 빈 목록으로 읽는다.
 */

/** 무료 크레딧 충전소 화면 경로. MY 아래라 MY 의 뒤로가기·폴백 규칙을 그대로 탄다. */
export const OFFERWALL_PATH = '/my/credits/free'

export interface OfferwallProvider {
  provider: string
  /** 서버가 정한 표시 이름. 번역하지 않는다. */
  title: string
  /** 회원 키가 이미 들어 있는 주소. 그대로 연다. */
  url: string
}

/**
 * iframe `src`·`<a href>` 로 들어가는 값이라 http(s) 만 받는다. `javascript:` 같은 주소가
 * 섞여 오면 그 항목을 버린다. 개발 서버(http)도 열 수 있게 http 는 허용한다.
 */
export function safeOfferwallUrl(value: unknown): string | null {
  if (typeof value !== 'string' || value.trim().length === 0) return null
  try {
    const url = new URL(value.trim())
    return url.protocol === 'https:' || url.protocol === 'http:' ? url.toString() : null
  } catch {
    return null
  }
}

/** 응답을 검증해 열 수 있는 항목만 남긴다. 배열이 아니면 빈 목록(= 꺼짐)이다. 같은 provider 는 처음 것만. */
export function parseOfferwallProviders(raw: unknown): OfferwallProvider[] {
  if (!Array.isArray(raw)) return []
  const seen = new Set<string>()
  const providers: OfferwallProvider[] = []
  for (const item of raw) {
    if (!item || typeof item !== 'object') continue
    const record = item as Record<string, unknown>
    const provider = typeof record.provider === 'string' ? record.provider.trim() : ''
    const url = safeOfferwallUrl(record.url)
    if (!provider || !url || seen.has(provider)) continue
    seen.add(provider)
    const title = typeof record.title === 'string' && record.title.trim().length > 0 ? record.title.trim() : provider
    providers.push({ provider, title, url })
  }
  return providers
}

/** 돌아왔을 때 잔액이 늘었으면 그만큼을 알린다. 모르거나 줄었으면 0. */
export function earnedCredits(before: number | null, after: number | null): number {
  if (before === null || after === null) return 0
  return after > before ? after - before : 0
}
