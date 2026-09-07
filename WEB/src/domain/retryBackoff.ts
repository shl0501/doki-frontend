/**
 * 재시도 간격 — iOS 의 두 백오프를 그대로 옮긴 순수 함수.
 *
 * - 회선 재연결(RtcVoiceSession.scheduleReconnect): min(2^(attempts-1), 8)초 → 1·2·4·8·8…
 *   게이트웨이가 세션을 1분 유예로 잡아 두니 서두를 것 없고, 너무 촘촘하면 죽은 네트워크에
 *   요청만 쌓인다.
 * - 약관 조회(TermsConsentView.loadTerms): 1<<attempt 초, 세 번 → 1·2·4
 */

/** attempts 는 1부터 센다. 0 이하가 들어오면 첫 시도로 본다. */
export function voiceReconnectDelayMs(attempts: number): number {
  const n = Math.max(1, Math.floor(attempts))
  return Math.min(2 ** (n - 1), 8) * 1000
}

export const TERMS_RETRY_ATTEMPTS = 3

/** attempt 는 0부터 센다. */
export function termsRetryDelayMs(attempt: number): number {
  return (1 << Math.max(0, Math.floor(attempt))) * 1000
}
