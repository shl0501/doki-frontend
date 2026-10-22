/**
 * 서버 오류를 화면에 띄울 문구로 바꾼다 — 언어별로.
 *
 * 서버의 `detail.message` 는 한국어다. 한국어 화면에서는 그대로 쓰는 게 가장 구체적이지만,
 * 다른 언어 화면에 한국어 문장이 그대로 뜨면 읽을 수 없다. 그래서 한국어가 아닌 화면은
 *   1) 아는 `detail.code` 면 그 코드의 번역 문구를,
 *   2) 모르는 코드인데 서버 문장이 한국어면 상태 코드별 일반 문구를,
 *   3) 서버 문장이 한국어가 아니면(영문 검증 오류 등) 서버 문장을 쓴다.
 * 번역은 부르는 쪽이 `translate` 로 넘긴다 — 이 파일이 i18n 모듈을 끌어오지 않아 테스트가 가볍다.
 */

/** 코드 → i18n 키. 키의 번역은 locale*.ts 에 있다. */
export const SERVER_CODE_MESSAGES: Readonly<Record<string, string>> = {
  INSUFFICIENT_CREDIT: 'paid.insufficient',
  PRICE_CHANGED: 'paid.priceChanged',
  ADULT_REQUIRED: 'paid.minor',
  IDENTITY_VERIFICATION_REQUIRED: 'identity.required',
  ADULT_SELF_DECLARATION_REQUIRED: 'adultGate.selfDeclare.message',
  REGION_RESTRICTED: 'adultGate.blocked.message',
  GUEST_CALL_LIMIT_REACHED: 'error.guestCallLimit',
  DAILY_FREE_UNLOCK_LIMIT_REACHED: 'error.dailyFreeUnlockLimit',
  DAILY_REPLY_LIMIT_REACHED: 'error.dailyReplyLimit',
  TEXT_CHAT_DISABLED: 'error.textChatDisabled',
}

/** 상태 코드별 일반 문구(i18n 키) — iOS `ConversationAPI.serverMessage` 의 한국어 폴백. */
export function statusFallbackKey(status: number): string {
  switch (status) {
    case 401:
      return 'error.loginRequired'
    case 404:
      return 'error.characterNotFound'
    case 422:
      return 'error.invalidMessage'
    case 502:
      return 'error.replyFailed'
    default:
      return 'error.sendFailed'
  }
}

const HANGUL = /[가-힣]/

export function serverErrorMessage(
  locale: string,
  status: number,
  code: string | null,
  serverText: string | null,
  translate: (key: string) => string,
): string {
  if (locale === 'ko-KR') return serverText ?? translate(statusFallbackKey(status))
  const known = code ? SERVER_CODE_MESSAGES[code] : undefined
  if (known) return translate(known)
  if (serverText && !HANGUL.test(serverText)) return serverText
  return translate(statusFallbackKey(status))
}

/** 이 모듈이 돌려줄 수 있는 번역 키 전부 — 커버리지 테스트가 펼친다. */
export const SERVER_ERROR_KEYS: readonly string[] = [
  ...Object.values(SERVER_CODE_MESSAGES),
  ...[401, 404, 422, 502, 500].map(statusFallbackKey),
]
