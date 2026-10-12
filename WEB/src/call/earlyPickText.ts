/** 문장 끝 표시. 말줄임·물결도 대사에선 문장을 끝낸다. */
const ENDINGS = '.!?。…~'

/** 이보다 짧은 앞부분은 감정을 가르기엔 모자라다("헐!", "응."). 다음 문장까지 붙여 본다. */
export const EARLY_PICK_MIN_CHARS = 5

/**
 * 흐르는 초안에서 **행동 영상을 고르러 보낼 앞부분**. 아직 이르면 null.
 *
 * 대사가 다 오기를 기다리면 고르는 왕복(약 1.5초)이 대사 길이만큼 늦게 시작한다. 첫 문장이면
 * 감정이 대개 드러나므로 그때 보낸다. 문장 끝 표시 **뒤에 글자가 더 와야** 끝으로 본다 —
 * "진짜?" 다음에 "!" 가 이어 붙을 수 있다.
 */
export function earlyPickText(draft: string): string | null {
  for (let i = 0; i < draft.length - 1; i += 1) {
    if (!ENDINGS.includes(draft[i]) || ENDINGS.includes(draft[i + 1])) continue
    const head = draft.slice(0, i + 1).trim()
    if (head.length >= EARLY_PICK_MIN_CHARS) return head
  }
  return null
}
