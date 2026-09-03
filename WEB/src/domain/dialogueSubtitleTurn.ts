import { DialogueSentenceBuffer } from './dialogueSentenceBuffer.ts'

/**
 * 한 턴에서 임시로 화면에 붙인 문장을 정확한 메시지 ID로 추적한다 — iOS `DialogueSubtitleTurn` 대응.
 *
 * 다른 비동기 메시지(사진 버블 등)가 중간에 들어와도 개수나 배열 끝 위치로 추측하지 않는다.
 * 예전 웹의 `removeLast(shownCount)` 가 바로 그 추측이었다.
 */
export interface DisplayedSentence {
  id: number
  text: string
}

export interface SubtitleReconciliation {
  removeIDs: number[]
  appendTexts: string[]
}

export class DialogueSubtitleTurn {
  private buffer = new DialogueSentenceBuffer()
  private shown: DisplayedSentence[] = []

  get current(): string {
    return this.buffer.current
  }

  get displayed(): DisplayedSentence[] {
    return [...this.shown]
  }

  append(text: string): string[] {
    return this.buffer.append(text)
  }

  finish(): string[] {
    return this.buffer.finish()
  }

  recordDisplayed(id: number, text: string): void {
    this.shown.push({ id, text })
  }

  /** 정본과 같으면 아무것도 안 바꾼다. 다르면 **추적 중인 ID만** 지우고 정본을 붙인다. */
  reconciliation(committed: string[]): SubtitleReconciliation {
    const shownTexts = this.shown.map((item) => item.text)
    const same =
      shownTexts.length === committed.length && shownTexts.every((text, index) => text === committed[index])
    if (same) return { removeIDs: [], appendTexts: [] }
    return { removeIDs: this.shown.map((item) => item.id), appendTexts: committed }
  }

  /** 재시도·취소 시 지워야 할 임시 메시지 ID를 돌려주고 턴 상태를 비운다. */
  cancel(): number[] {
    const ids = this.shown.map((item) => item.id)
    this.reset()
    return ids
  }

  /** 정본과 대조가 끝난 뒤 추적 상태만 비운다. 확정 메시지는 지우지 않는다. */
  complete(): void {
    this.reset()
  }

  private reset(): void {
    this.buffer.reset()
    this.shown = []
  }
}
