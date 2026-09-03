import { PACER_BASE_RATE_CPS, PACER_CATCHUP_BACKLOG, PACER_DRAIN_POLL_MS } from '../config/constants.ts'
import { DialoguePacing } from '../domain/dialogueSentenceBuffer.ts'

/**
 * 서버가 덩어리로 주는 대사를 화면에서 **한 글자씩** 풀어 준다 — iOS `StreamTextPacer.swift` 포팅.
 *
 * chat-svc 는 Gemini 청크(대개 39~56자)를 그대로 흘려보낸다. 받는 즉시 그리면 45자가 한 번에
 * 튀어나온다. 예전에는 어절 단위로 냈는데 두 가지가 나빴다 — **첫 글자가 늦고**(공백이 와야
 * 확정) **간격이 튄다**(어절 길이 1~7자). 글자 단위는 첫 글자가 도착 즉시 나가고 간격이 늘 일정하다.
 * 대신 **문장 끝에서만** 한 박자(0.35s) 쉬어 숨 고르는 자리를 만든다.
 *
 * 속도는 턴이 시작될 때 한 번 정하고 끝까지 안 바꾼다(`lockedRate`) — 매 글자마다 남은 버퍼를
 * 보고 다시 계산하면 한 문장 안에서도 빨라졌다 느려진다. 서버 전송이 끝난 뒤에 정한다(첫 델타는
 * 2자라 그때 재면 늘 기본 속도로 잠긴다).
 *
 * `setTimeout` 은 전역을 쓴다 — `node --test` 에서도 돈다.
 */
export interface StreamTextPacerOptions {
  baseRate?: number
  catchUpThreshold?: number
}

export class StreamTextPacer {
  private readonly onReveal: (letter: string) => void
  private readonly baseRate: number
  private readonly catchUpThreshold: number

  private buffer: string[] = []
  private lockedRate: number | null = null
  /** 청크가 문장부호에서 끝났을 때 다음 글자를 보고 경계를 확정하기 위한 상태. */
  private pendingSentenceBoundary = false
  /** 서버가 더 보낼 게 없다. 남은 글자만 흘려보내면 이 턴이 끝난다. */
  private inputFinished = false
  private running = false
  /** reset 마다 올라간다. 돌던 루프는 자기 epoch 이 아니면 스스로 접는다. */
  private epoch = 0

  constructor(onReveal: (letter: string) => void, options: StreamTextPacerOptions = {}) {
    this.onReveal = onReveal
    this.baseRate = options.baseRate ?? PACER_BASE_RATE_CPS
    this.catchUpThreshold = options.catchUpThreshold ?? PACER_CATCHUP_BACKLOG
  }

  /** 서버에서 받은 조각을 넣는다. 표시는 이 호출과 무관하게 제 속도로 진행된다. */
  append(text: string): void {
    if (!text) return
    this.buffer.push(...Array.from(text))
    this.inputFinished = false
    this.start()
  }

  /**
   * 서버 전송이 끝났다고 알린다. **남은 걸 쏟아내지 않는다** — 서버는 2.8초에 끝나는데
   * 표시는 15초짜리라, 여기서 비우면 나머지가 통째로 튄다.
   */
  finishInput(): void {
    this.inputFinished = true
  }

  /** 버퍼가 다 흘러나갈 때까지 기다린다. 호출부는 이걸 기다린 뒤 정본으로 맞춘다. */
  async drain(): Promise<void> {
    const mine = this.epoch
    while (this.epoch === mine && (this.buffer.length > 0 || this.running)) {
      await sleep(PACER_DRAIN_POLL_MS)
    }
  }

  /** 버린다. 초안이 무효가 됐을 때(`draft_reset`)나 턴이 폐기될 때 부른다. reset 뒤에도 다시 append 할 수 있다. */
  reset(): void {
    this.epoch += 1
    this.buffer = []
    this.inputFinished = false
    this.lockedRate = null
    this.pendingSentenceBoundary = false
  }

  private start(): void {
    if (this.running) return
    this.running = true
    void this.loop(this.epoch).finally(() => {
      this.running = false
      // reset 직후 append 가 옛 루프가 잠든 사이에 들어왔으면 새 epoch 으로 다시 돈다.
      if (this.buffer.length > 0) this.start()
    })
  }

  private async loop(mine: number): Promise<void> {
    // **첫 글자는 즉시 내보낸다.** 다음 글자를 낼 **시각**을 기준으로 돈다 — `sleep(간격)` 을
    // 반복하면 매번 늦은 만큼이 쌓여 뒤로 갈수록 느려진다. 목표 시각에서 지금을 빼면 상쇄된다.
    let due = now()
    while (this.epoch === mine) {
      if (this.pendingSentenceBoundary && this.buffer.length > 0) {
        this.pendingSentenceBoundary = false
        const pause = DialoguePacing.confirmedPause(this.buffer[0])
        if (pause > 0) {
          await sleep(pause * 1000)
          if (this.epoch !== mine) break
          due = now()
        }
      }
      const letter = this.buffer.shift()
      if (letter === undefined) break
      this.onReveal(letter)
      const next = this.buffer.length > 0 ? this.buffer[0] : null
      // 한 글자마다 같은 간격으로 쉰다. 문장 끝에서는 다음 문장으로 넘어가기 전에 한 박자 더 쉰다.
      const seconds = DialoguePacing.revealInterval(letter, next, this.inputFinished, this.currentRate())
      this.pendingSentenceBoundary = DialoguePacing.awaitsBoundaryConfirmation(letter, next, this.inputFinished)
      due += seconds * 1000
      const wait = due - now()
      if (wait > 0) {
        await sleep(wait)
      } else if (wait < -500) {
        // 너무 많이 밀렸으면(앱이 잠깐 바빴다) 기준을 지금으로 당긴다. 안 그러면 밀린 만큼 한꺼번에 쏟아진다.
        due = now()
      }
    }
  }

  /** 이번 턴의 속도(초당 글자). **한 번 정하면 턴이 끝날 때까지 그대로다.** 전송이 끝난 뒤에만 잠근다. */
  private currentRate(): number {
    if (this.lockedRate !== null) return this.lockedRate
    const backlog = this.buffer.length
    const rate =
      backlog > this.catchUpThreshold
        ? this.baseRate * Math.min(2, backlog / this.catchUpThreshold)
        : this.baseRate
    if (this.inputFinished) this.lockedRate = rate
    return rate
  }
}

function now(): number {
  return typeof performance !== 'undefined' ? performance.now() : Date.now()
}

function sleep(ms: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, ms))
}
