/**
 * 스트리밍 대사를 문장 단위 말풍선으로 나누는 완충기 — iOS `DialogueSentenceBuffer.swift` 대응.
 *
 * 마침표만 보고 즉시 자르면 소수점과 `?!` 같은 연속 부호를 잘못 나눈다. 문장 부호가 끝난 뒤
 * 공백이나 줄바꿈이 확인됐을 때만 앞 문장을 확정하고, 응답 종료 시 남은 꼬리를 마지막 문장으로 내보낸다.
 *
 * 순수 TS — React/fetch 무의존, `node --test` 로 검증한다.
 */

export const SENTENCE_ENDERS: ReadonlySet<string> = new Set(['.', '!', '?', '…', '~'])

function isWhitespace(ch: string): boolean {
  return /\s/u.test(ch)
}

export class DialogueSentenceBuffer {
  private currentText = ''
  /** 마지막 비공백 글자가 문장 종결 부호였는지 기억한다. 새 글자를 받을 때마다 전체를 다시 훑지 않는다. */
  private waitingForBoundaryWhitespace = false

  get current(): string {
    return this.currentText
  }

  append(text: string): string[] {
    if (!text) return []
    const sentences: string[] = []
    for (const ch of text) {
      if (isWhitespace(ch) && this.waitingForBoundaryWhitespace) {
        const sentence = this.currentText.trim()
        if (sentence.length > 0) sentences.push(sentence)
        this.currentText = ''
        this.waitingForBoundaryWhitespace = false
        continue
      }
      // 문장 사이의 여러 공백은 새 말풍선 앞에 남기지 않는다.
      if (isWhitespace(ch) && this.currentText.length === 0) continue

      this.currentText += ch
      if (SENTENCE_ENDERS.has(ch)) {
        this.waitingForBoundaryWhitespace = true
      } else if (!isWhitespace(ch)) {
        // `3.14`처럼 종결 부호 뒤에 바로 글자가 오면 문장 경계가 아니다.
        this.waitingForBoundaryWhitespace = false
      }
    }
    return sentences
  }

  finish(): string[] {
    const tail = this.currentText.trim()
    this.reset()
    return tail.length === 0 ? [] : [tail]
  }

  reset(): void {
    this.currentText = ''
    this.waitingForBoundaryWhitespace = false
  }
}

/** 텍스트 하나, 또는 서버 세그먼트 배열을 문장 배열로. 세그먼트는 문장 경계와 일치한다고 가정하지 않고
 *  한 대사로 합친 뒤 화면 말풍선 기준으로 다시 나눈다. */
export function sentencesIn(input: string | string[]): string[] {
  const whole = Array.isArray(input)
    ? input
        .map((segment) => segment.trim())
        .filter((segment) => segment.length > 0)
        .join(' ')
    : input
  const buffer = new DialogueSentenceBuffer()
  const sentences = buffer.append(whole)
  sentences.push(...buffer.finish())
  return sentences
}

/** 오프닝처럼 사용자 입력과 경합할 수 있는 비동기 작업의 세대를 구분한다. */
export class DialogueGeneration {
  private tokenValue = 0

  get token(): number {
    return this.tokenValue
  }

  invalidate(): void {
    this.tokenValue += 1
  }

  accepts(candidate: number): boolean {
    return candidate === this.tokenValue
  }
}

/**
 * 통화 화면에서 펼쳐 볼 수 있는 **현재 대화 턴**의 메시지 ID를 순서대로 보관한다.
 * 사용자 발화 하나와 이어지는 캐릭터 문장들을 묶고, 지난 턴은 섞지 않는다.
 */
export class DialogueTurnHistory {
  private ids: number[] = []

  get messageIDs(): number[] {
    return [...this.ids]
  }

  beginTurn(): void {
    this.ids = []
  }

  record(messageID: number): void {
    if (this.ids.includes(messageID)) return
    this.ids.push(messageID)
  }

  remove(removedIDs: number[]): void {
    if (removedIDs.length === 0) return
    const removed = new Set(removedIDs)
    this.ids = this.ids.filter((id) => !removed.has(id))
  }
}

/** 글자 노출 간격을 한곳에서 정해 스트리밍과 테스트가 같은 규칙을 쓴다(iOS `DialoguePacing`). */
export const DialoguePacing = {
  /** 문장 끝에서 한 박자 쉬는 시간(초). */
  sentencePause: 0.35,

  revealInterval(
    after: string,
    next: string | null = null,
    inputFinished = true,
    charactersPerSecond = 20,
  ): number {
    const ordinary = charactersPerSecond > 0 ? 1 / charactersPerSecond : 0
    if (!SENTENCE_ENDERS.has(after)) return ordinary
    // `?!` 같은 연속 부호는 마지막 부호에서 한 번만 쉬고, `3.14`처럼 바로 글자가 이어지는 점은
    // 문장 경계로 보지 않는다. 다음 글자가 아직 안 왔다면 입력 종료 때만 확정 경계로 취급한다.
    const confirmed = next !== null ? isWhitespace(next) && !SENTENCE_ENDERS.has(next) : inputFinished
    return ordinary + (confirmed ? DialoguePacing.sentencePause : 0)
  },

  awaitsBoundaryConfirmation(after: string, next: string | null, inputFinished: boolean): boolean {
    return SENTENCE_ENDERS.has(after) && next === null && !inputFinished
  },

  confirmedPause(next: string): number {
    return isWhitespace(next) ? DialoguePacing.sentencePause : 0
  },
}
