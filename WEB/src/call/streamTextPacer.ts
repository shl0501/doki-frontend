import {
  PACER_BASE_RATE_CPS,
  PACER_CATCHUP_BACKLOG,
  PACER_DRAIN_POLL_MS,
  PACER_MAX_HELD_TAIL,
  PACER_TICK_MS,
} from '../config/constants'

/**
 * 서버가 덩어리로 주는 대사를 화면에서 **어절 단위로** 풀어 준다 — iOS
 * `StreamTextPacer.swift` 포팅.
 *
 * chat-svc 는 Gemini 청크(대개 39~56자)를 그대로 흘려보낸다. 받는 즉시 그리면 45자가
 * 한 번에 튀어나오고, 글자 하나씩 그리면 어절 중간에서 끊긴다("안녕하"까지만 보이는
 * 순간이 계속 생긴다). 그래서 공백으로 나뉜 어절 단위로 드러낸다 — 한국어 어절은
 * 3~4자라 눈이 따라가기에 자연스럽다.
 *
 * 속도는 글자 수로 잰다(초당 11자). 밀리면 2배까지만 가속한다.
 */
export class StreamTextPacer {
  private readonly onReveal: (word: string) => void
  private buffer = ''
  /** 서버가 더 보낼 게 없다. 마지막 어절을 붙잡아 둘 이유가 사라진다. */
  private inputFinished = false
  private running = false
  /** reset 마다 올라간다. 돌던 루프는 자기 epoch 이 아니면 스스로 접는다. */
  private epoch = 0

  constructor(onReveal: (word: string) => void) {
    this.onReveal = onReveal
  }

  /** 서버에서 받은 조각을 넣는다. 표시는 이 호출과 무관하게 제 속도로 진행된다. */
  append(text: string) {
    if (!text) return
    this.buffer += text
    this.inputFinished = false
    this.start()
  }

  /**
   * 서버 전송이 끝났다고 알린다. **남은 걸 쏟아내지 않는다** — 서버는 2.8초에 끝나는데
   * 표시는 15초짜리라, 여기서 비우면 나머지가 통째로 튄다. 마지막 어절까지 붙잡아 두던
   * 규칙만 풀어 준다.
   */
  finishInput() {
    this.inputFinished = true
  }

  /** 버퍼가 다 흘러나갈 때까지 기다린다. 호출부는 이걸 기다린 뒤 정본으로 맞춘다. */
  async drain(): Promise<void> {
    const mine = this.epoch
    while (this.epoch === mine && (this.buffer.length > 0 || this.running)) {
      await sleep(PACER_DRAIN_POLL_MS)
    }
  }

  /**
   * 버린다. 초안이 무효가 됐을 때(`draft_reset`)나 턴이 폐기될 때 부른다.
   * iOS 처럼 reset 뒤에도 다시 append 할 수 있다 — 같은 턴이 이어질 수 있어서다.
   */
  reset() {
    this.epoch += 1
    this.buffer = ''
    this.inputFinished = false
  }

  private start() {
    if (this.running) return
    this.running = true
    void this.loop(this.epoch).finally(() => {
      this.running = false
      // reset 직후 append 가 옛 루프가 잠든 사이에 들어왔으면 새 epoch 으로 다시 돈다.
      if (this.buffer.length > 0) this.start()
    })
  }

  private async loop(mine: number) {
    while (this.epoch === mine) {
      const word = this.takeWord()
      if (word === null) {
        // 아직 어절이 안 끝났다. 다음 조각을 기다린다.
        if (this.buffer.length === 0) break
        await sleep(PACER_TICK_MS)
        continue
      }
      this.onReveal(word)
      // **어절 길이에 비례해 쉰다.** 예산 적립 방식은 간격이 들쭉날쭉해서, 같은 평균
      // 속도라도 훅 빨라지는 순간이 생긴다. 길이로 직접 계산하면 리듬이 고르다.
      await sleep((word.length / this.currentRate()) * 1000)
    }
  }

  /** 지금 속도(초당 글자). 너무 밀리면 조금 빨라진다 — 2배까지만. */
  private currentRate(): number {
    const backlog = this.buffer.length
    if (backlog <= PACER_CATCHUP_BACKLOG) return PACER_BASE_RATE_CPS
    return PACER_BASE_RATE_CPS * Math.min(2, backlog / PACER_CATCHUP_BACKLOG)
  }

  /**
   * 확정된 어절 하나를 꺼낸다. 아직 안 끝났으면 null.
   *
   * 마지막 어절은 남겨 둔다 — 뒤에 글자가 더 붙을 수 있어서, 지금 내보내면 그 어절이
   * 두 번에 나뉘어 그려진다. 공백이 한참 안 오면(24자) 그때는 내보낸다.
   */
  private takeWord(): string | null {
    if (this.buffer.length === 0) return null

    let settled: number
    const lastSpace = findLastWhitespace(this.buffer)
    if (lastSpace >= 0) {
      settled = lastSpace + 1
    } else if (this.inputFinished || this.buffer.length >= PACER_MAX_HELD_TAIL) {
      settled = this.buffer.length
    } else {
      return null
    }

    const end = this.wordEnd(settled)
    if (end === null) return null
    const word = this.buffer.slice(0, end)
    this.buffer = this.buffer.slice(end)
    return word
  }

  /** 버퍼 앞 어절의 끝(뒤따르는 공백 포함). `limit` 을 넘지 않는다. */
  private wordEnd(limit: number): number | null {
    if (limit <= 0) return null
    let index = 0
    while (index < limit && !isWhitespace(this.buffer[index])) index += 1
    while (index < limit && isWhitespace(this.buffer[index])) index += 1
    return index > 0 ? index : null
  }
}

function isWhitespace(ch: string): boolean {
  return /\s/.test(ch)
}

function findLastWhitespace(text: string): number {
  for (let i = text.length - 1; i >= 0; i -= 1) {
    if (isWhitespace(text[i])) return i
  }
  return -1
}

function sleep(ms: number): Promise<void> {
  return new Promise((resolve) => window.setTimeout(resolve, ms))
}
