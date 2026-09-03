import type { RtcVoiceSession } from './rtc/rtcVoiceSession'

/**
 * 연결 화면이 만든 회선을 통화 화면에 넘기는 홀더 — iOS `ContentView.callVoice` → `VideoCallView.sharedVoice`.
 *
 * 첫 마디 요청에 `ttsClientId` 가 실리려면 통화 화면이 뜰 때 회선이 **이미 서 있어야** 한다.
 * 통화 화면에서 열기 시작하면 첫 턴이 mp3 폴백으로 간다.
 *
 * router state 에는 실을 수 없다 — `history.state` 는 structured-clone 이라 인스턴스가 못 들어가고,
 * 새로고침 뒤에 죽은 값이 남는다. 모듈 홀더로 두고 키(`characterId:stage:nonce`)로 짝을 맞춘다.
 *
 * StrictMode 대비: `claim` 은 멱등(같은 key 재요청에 같은 인스턴스), 연결 화면의 `discard` 는
 * 언마운트 즉시가 아니라 `setTimeout(0)` 뒤 "여전히 미claim" 일 때만 — setup→cleanup→setup 재생에서
 * 방금 연 세션을 죽이지 않는다.
 */
interface Offer {
  key: string
  session: RtcVoiceSession
  claimed: boolean
}

let current: Offer | null = null

export const voiceSessionHandoff = {
  makeKey(characterId: string | number, stage: number | null): string {
    return `${characterId}:${stage ?? 0}:${crypto.randomUUID().slice(0, 6)}`
  },

  /** 연결 화면이 navigate(replace) 직전에 부른다. 이전 제안이 남아 있으면 닫는다. */
  offer(key: string, session: RtcVoiceSession): void {
    if (current && current.session !== session && !current.claimed) current.session.close()
    current = { key, session, claimed: false }
  },

  /** 통화 화면이 마운트 시 부른다. 없으면 null — 스스로 새 회선을 만든다(새로고침 직행). */
  claim(key: string): RtcVoiceSession | null {
    if (!current || current.key !== key) return null
    current.claimed = true
    return current.session
  },

  /** 연결이 취소됐을 때. 이미 가져갔으면 아무것도 하지 않는다. */
  discard(key: string): void {
    if (!current || current.key !== key || current.claimed) return
    current.session.close()
    current = null
  },

  /** 통화 화면이 다 쓰고 닫을 때 홀더도 비운다. */
  release(key: string): void {
    if (current && current.key === key) current = null
  },
}
