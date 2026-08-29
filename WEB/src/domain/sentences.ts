import { SENTENCE_TERMINATORS } from '../config/constants'

/**
 * 완성된 문장 하나를 잘라 낸다 — iOS `ChatRoomView.takeSentence` 포팅.
 *
 * chat-svc 가 문장을 나누는 기준과 같은 부호(`.!?…~`)를 쓴다 — 다르게 자르면
 * `output_ready` 에서 매번 다시 그리게 된다. 부호가 연달아 오면(…, ?!) 다 포함한다.
 *
 * 반환: [잘린 문장 | null, 남은 버퍼]. 아직 문장이 안 됐으면 [null, 원본].
 */
export function takeSentence(buffer: string): [string | null, string] {
  let rest = buffer
  for (;;) {
    let end = -1
    for (let i = 0; i < rest.length; i += 1) {
      if (SENTENCE_TERMINATORS.includes(rest[i])) {
        end = i
        break
      }
    }
    if (end < 0) return [null, rest]

    let cut = end + 1
    while (cut < rest.length && SENTENCE_TERMINATORS.includes(rest[cut])) cut += 1
    const sentence = rest.slice(0, cut).trim()
    rest = rest.slice(cut)
    if (sentence) return [sentence, rest]
    // 부호만 있고 내용이 비었으면 버리고 계속 찾는다.
  }
}

/** 버퍼를 문장 배열 + 꼬리로 전부 자른다. */
export function splitSentences(buffer: string): { sentences: string[]; tail: string } {
  const sentences: string[] = []
  let rest = buffer
  for (;;) {
    const [sentence, next] = takeSentence(rest)
    if (sentence === null) return { sentences, tail: next }
    sentences.push(sentence)
    rest = next
  }
}
