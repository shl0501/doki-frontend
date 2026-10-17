/**
 * 사진 채팅(photo_chat) 연출 속도 기본값(ms). 서버 `presentation.timing` 이 키별로 덮는다 —
 * 앱 재심사 없이 서버로 바꿀 수 있게 값은 여기 기본값으로만 둔다(docs/specs/2026-10-14-stage-intro-tuning.md §4).
 */
export const PHOTO_CHAT_TIMING = {
  typing_ms: 600,
  message_gap_ms: 900,
  // 2026-10-18 글 써지는 속도를 45ms 하나로 맞춘다(프롤로그·자막·첫마디, 처음 45·55·60). 서버 timing 덮어쓰기는 그대로 이긴다.
  char_ms: 45,
  sub_char_ms: 45,
  prologue_hold_ms: 1000,
  sub_hold_ms: 900,
  photo_loading_ms: 1300,
  photo_hold_ms: 900,
  expand_ms: 750,
  crossfade_ms: 1600,
  choice_confirm_ms: 320,
  /** 프롤로그 글을 지울 때 글자당 ms. 0 이면 한 번에 비운다(2026-10-14). 14 면 예전처럼 뒤에서부터 지운다. */
  erase_char_ms: 0,
  /** 첫마디(ending_line) 글자 속도. 2026-10-18 45ms 로 통일(처음 60). */
  ending_char_ms: 45,
}
export type PhotoChatTiming = typeof PHOTO_CHAT_TIMING

/** 서버 `timing` 으로 기본값을 덮는다. 모르는 키·숫자가 아닌 값은 버린다. */
export function photoChatTiming(override?: Record<string, number> | null): PhotoChatTiming {
  const result = { ...PHOTO_CHAT_TIMING }
  for (const key of Object.keys(result) as (keyof PhotoChatTiming)[]) {
    const value = override?.[key]
    if (typeof value === 'number' && Number.isFinite(value) && value >= 0) result[key] = value
  }
  return result
}
