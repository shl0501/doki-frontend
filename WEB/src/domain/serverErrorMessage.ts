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
  IDENTITY_VERIFICATION_REQUIRED: '본인인증이 필요해요',
  ADULT_SELF_DECLARATION_REQUIRED: 'adultGate.selfDeclare.message',
  REGION_RESTRICTED: 'adultGate.blocked.message',
  GUEST_CALL_LIMIT_REACHED: '로그인하면 계속 통화할 수 있어요',
  DAILY_FREE_UNLOCK_LIMIT_REACHED: '오늘 무료로 열 수 있는 횟수를 다 썼어요. 내일 다시 열 수 있어요.',
  DAILY_REPLY_LIMIT_REACHED: '오늘 대화를 모두 나눴어요. 내일 다시 만나요.',
  TEXT_CHAT_DISABLED: '대화는 영상통화에서 나눌 수 있어요. 영상통화를 시작해 보세요.',
}

/** 상태 코드별 일반 문구(i18n 키) — iOS `ConversationAPI.serverMessage` 의 한국어 폴백. */
export function statusFallbackKey(status: number): string {
  switch (status) {
    case 401:
      return '로그인이 필요합니다.'
    case 404:
      return '캐릭터를 찾을 수 없습니다.'
    case 422:
      return '메시지 형식이 올바르지 않습니다.'
    case 502:
      return '캐릭터 응답 생성에 실패했습니다. 잠시 후 다시 시도해 주세요.'
    default:
      return '메시지 전송에 실패했습니다.'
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
