/**
 * "이 대사를 다시 들을 수 있는가"를 정하는 규칙. 통화 화면의 다시 듣기 버튼이 이것만 본다.
 *
 * 한 턴의 소리는 두 갈래로 온다:
 *  - 회선(WebRTC) — 남는 게 없어서 서버 원장(`turnId`)에서 조각을 다시 받아야 한다.
 *  - 파일(mp3) — 회선 없는 폴백(비스트리밍 턴). 주소를 이미 손에 들고 있다.
 * 둘 다 있으면 회선 쪽을 고른다. 원장이 정본이다. (저작 첫 마디도 이제 회선으로 오므로
 * 원장에 남는다 — 파일로 오던 시절의 특례는 2026-09-17 에 없앴다.)
 *
 * `landed` 는 자막까지 다 흐른 뒤에야 선다 — 말이 나오는 중에 다시 듣기를 열어 두면
 * 같은 대사가 두 겹으로 들린다.
 */

export interface TurnVoice {
  /** 스트림 응답 헤더 `x-chat-turn-id`. 비스트리밍 턴에는 없다. */
  turnId: string | null
  /** 이 턴에 소리가 있었는가(회선으로 실어 보냈거나 파일을 받았다). */
  voiced: boolean
  /** 파일로 튼 소리의 원격 주소. */
  fileUrl: string | null
  /** 답이 자막까지 다 흘렀는가. */
  landed: boolean
}

export type ReplaySource = { kind: 'stream'; turnId: string } | { kind: 'file'; url: string }

/** 무엇으로 다시 틀 수 있는가. 없으면 null — 버튼 자체를 그리지 않는다. */
export function replaySource(voice: TurnVoice | undefined): ReplaySource | null {
  if (!voice || !voice.landed) return null
  if (voice.voiced && voice.turnId) return { kind: 'stream', turnId: voice.turnId }
  if (voice.fileUrl) return { kind: 'file', url: voice.fileUrl }
  return null
}

/**
 * 누를 수 있는가. 보내는 중·첫 마디·자막이 흐르는 중이거나 이미 무언가 말하고 있으면 막는다 —
 * 다시 듣기는 지금 나는 소리와 겹치면 안 된다.
 */
export function canReplay(
  source: ReplaySource | null,
  gate: { isSending: boolean; isOpening: boolean; subtitlePresenting: boolean; speaking: boolean },
): boolean {
  if (!source) return false
  return !gate.isSending && !gate.isOpening && !gate.subtitlePresenting && !gate.speaking
}

/**
 * 버튼을 다는 자리 — 한 턴의 **마지막** 캐릭터 문장 하나뿐이다. 문장마다 달면 같은 소리를
 * 가리키는 버튼이 서너 개씩 생긴다. 턴 키가 음수인 것(흐르는 꼬리 -1)은 세지 않는다.
 */
export function replayAnchors(
  messages: readonly { id: number; fromMe: boolean; turnKey: number }[],
): Set<number> {
  const last = new Map<number, number>()
  for (const message of messages) {
    if (message.fromMe || message.turnKey < 0) continue
    last.set(message.turnKey, message.id)
  }
  return new Set(last.values())
}
