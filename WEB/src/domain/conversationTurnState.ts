/**
 * 대화 턴 스트림의 상태머신 — iOS `ConversationTurnState`(ConversationTurnStream.swift) 대응.
 *
 * SSE 로 오는 봉투(`ConversationStreamEnvelope`)를 순서대로 먹고, 화면이 해야 할 일(`Effect`)만
 * 돌려준다. fetch·React 무의존이라 `node --test` 로 검증한다.
 *
 * 검증 규칙(프로토콜 위반이면 `needsRecovery` 를 세우고 초안을 지운다):
 * - accepted: jobId 비었거나 attempt<1, 다른 jobId → 복구. 같은 (jobId, attempt) 재수신은 멱등.
 * - draft_delta: jobId/attempt/draftId 불일치, 첫 seq≠0, seq 건너뜀 → 복구. seq 역행은 무시.
 * - output_ready: durableCursor 보다 오래된 id 는 무시. 성공한 초안은 화면에서 지우지 않는다 —
 *   UI 페이서가 남은 글자를 끝까지 드러낸 뒤 정본과 맞춰야 문장이 순간이동하지 않는다.
 */

export interface StreamAccepted {
  generationJobId: string
  attempt: number
  executionMode: string
}

export interface StreamDraftDelta {
  generationJobId: string
  attempt: number
  draftId: string
  seq: number
  text: string
}

export interface StreamDraftReset {
  attempt: number
  discardedDraftId: string
  reasonCode: string | null
}

export interface StreamSentence {
  generationJobId: string
  attempt: number
  text: string
}

export interface StreamOutputReady {
  generationJobId: string
  attempt: number
  turnNo: number | null
  segments: { segmentId: string | null; text: string }[]
}

export interface StreamFailure {
  errorCode: string | null
  retryable: boolean
}

export interface StreamAffinityLastTurn {
  turnNo: number
  turnTotal: number
  topCategory: string | null
}

export interface StreamAffinity {
  score: number
  target: number
  rulesVersion: string | null
  lastTurn: StreamAffinityLastTurn | null
}

export interface StreamAssessmentReady {
  generationJobId: string
  attempt: number
  turnNo: number
  affinity: StreamAffinity
}

export type ConversationStreamEvent =
  | { type: 'accepted'; accepted: StreamAccepted }
  | { type: 'draft_delta'; delta: StreamDraftDelta }
  | { type: 'draft_reset'; reset: StreamDraftReset }
  | { type: 'sentence'; sentence: StreamSentence }
  | { type: 'output_ready'; ready: StreamOutputReady }
  | { type: 'assessment_ready'; assessment: StreamAssessmentReady }
  | { type: 'failed'; failure: StreamFailure }
  | { type: 'ignored' }

/** SSE 프레임 하나. `id` 는 서버가 붙인 내구 커서(재수신 시 Last-Event-ID). */
export interface ConversationStreamEnvelope {
  id: number | null
  event: ConversationStreamEvent
}

export type ConversationTurnEffect =
  | { type: 'accepted'; jobId: string; attempt: number; executionMode: string }
  | { type: 'appendDraft'; delta: string; complete: string }
  | { type: 'clearDraft' }
  | { type: 'commit'; segments: string[] }
  | { type: 'affinity'; assessment: StreamAssessmentReady }

export type TurnPhase = 'idle' | 'open' | 'succeeded' | 'failed'

export class ConversationTurnState {
  phase: TurnPhase = 'idle'
  jobId: string | null = null
  attempt: number | null = null
  executionMode: string | null = null
  durableCursor: number | null = null
  draftId: string | null = null
  nextSeq = 0
  draftText = ''
  draftUnusable = false
  needsRecovery = false
  retryableFailure = false
  assessmentReceived = false

  prepareNextAttempt(): void {
    this.phase = 'open'
    this.draftId = null
    this.nextSeq = 0
    this.draftText = ''
    this.draftUnusable = false
    this.needsRecovery = false
    this.retryableFailure = false
  }

  reduce(envelope: ConversationStreamEnvelope): ConversationTurnEffect[] {
    const { event } = envelope
    // assessment_ready 는 output_ready 뒤에 오는 것이 정상 계약이다. 성공 종단 뒤에도
    // 이것 하나는 받아야 하고, 실패 종단 뒤의 모든 이벤트는 예전처럼 버린다.
    if (this.phase === 'failed') return []
    if (this.phase === 'succeeded' && event.type !== 'assessment_ready') return []
    switch (event.type) {
      case 'accepted':
        return this.reduceAccepted(event.accepted, envelope.id)
      case 'draft_delta':
        return this.reduceDraft(event.delta)
      case 'draft_reset':
        return this.reduceReset(event.reset)
      case 'sentence':
        return this.reduceSentence(event.sentence, envelope.id)
      case 'output_ready':
        return this.reduceOutputReady(event.ready, envelope.id)
      case 'assessment_ready':
        return this.reduceAssessment(event.assessment, envelope.id)
      case 'failed':
        return this.reduceFailed(event.failure, envelope.id)
      default:
        return []
    }
  }

  markProtocolRecovery(): ConversationTurnEffect[] {
    this.draftUnusable = true
    this.needsRecovery = true
    return this.clearDraftEffect()
  }

  private reduceAccepted(accepted: StreamAccepted, id: number | null): ConversationTurnEffect[] {
    if (accepted.generationJobId.length === 0 || accepted.attempt < 1) return this.markProtocolRecovery()
    if (this.jobId !== null && this.jobId !== accepted.generationJobId) return this.markProtocolRecovery()
    if (this.attempt !== null && accepted.attempt < this.attempt) return []
    if (this.jobId === accepted.generationJobId && this.attempt === accepted.attempt) {
      this.advanceCursor(id)
      return []
    }
    this.jobId = accepted.generationJobId
    this.attempt = accepted.attempt
    this.executionMode = accepted.executionMode
    this.phase = 'open'
    this.advanceCursor(id)
    return [
      {
        type: 'accepted',
        jobId: accepted.generationJobId,
        attempt: accepted.attempt,
        executionMode: accepted.executionMode,
      },
    ]
  }

  private reduceDraft(delta: StreamDraftDelta): ConversationTurnEffect[] {
    if (this.draftUnusable) return []
    if (this.jobId !== null && this.jobId !== delta.generationJobId) return this.markProtocolRecovery()
    if (this.attempt !== null && this.attempt !== delta.attempt) return this.markProtocolRecovery()
    if (this.draftId !== null && this.draftId !== delta.draftId) return this.markProtocolRecovery()
    if (this.draftId === null && delta.seq !== 0) return this.markProtocolRecovery()
    if (this.draftId !== null && delta.seq < this.nextSeq) return []
    if (this.draftId !== null && delta.seq > this.nextSeq) return this.markProtocolRecovery()
    this.draftId = delta.draftId
    this.nextSeq = delta.seq + 1
    this.draftText += delta.text
    return [{ type: 'appendDraft', delta: delta.text, complete: this.draftText }]
  }

  private reduceReset(reset: StreamDraftReset): ConversationTurnEffect[] {
    if (this.attempt !== null && this.attempt !== reset.attempt) return this.markProtocolRecovery()
    if (this.draftId !== null && this.draftId !== reset.discardedDraftId) return this.markProtocolRecovery()
    return this.clearDraftEffect()
  }

  private reduceSentence(sentence: StreamSentence, id: number | null): ConversationTurnEffect[] {
    if (this.jobId !== null && this.jobId !== sentence.generationJobId) return this.markProtocolRecovery()
    this.advanceCursor(id)
    return []
  }

  private reduceOutputReady(ready: StreamOutputReady, id: number | null): ConversationTurnEffect[] {
    if (this.jobId !== null && this.jobId !== ready.generationJobId) return this.markProtocolRecovery()
    if (this.attempt !== null && this.attempt !== ready.attempt) return this.markProtocolRecovery()
    if (id !== null && this.durableCursor !== null && id < this.durableCursor) return []
    this.phase = 'succeeded'
    this.advanceCursor(id)
    // 성공한 초안은 화면에서 지우지 않는다(위 주석).
    this.draftId = null
    this.nextSeq = 0
    this.draftText = ''
    const segments = ready.segments.map((s) => s.text).filter((t) => t.length > 0)
    return [{ type: 'commit', segments }]
  }

  private reduceFailed(failure: StreamFailure, id: number | null): ConversationTurnEffect[] {
    if (id !== null && this.durableCursor !== null && id < this.durableCursor) return []
    this.phase = 'failed'
    this.retryableFailure = failure.retryable
    this.advanceCursor(id)
    return this.clearDraftEffect()
  }

  private reduceAssessment(assessment: StreamAssessmentReady, id: number | null): ConversationTurnEffect[] {
    if (this.jobId !== null && this.jobId !== assessment.generationJobId) return this.markProtocolRecovery()
    if (this.attempt !== null && this.attempt !== assessment.attempt) return this.markProtocolRecovery()
    if (id !== null && this.durableCursor !== null && id <= this.durableCursor) return []
    if (this.assessmentReceived) return []
    this.assessmentReceived = true
    this.advanceCursor(id)
    return [{ type: 'affinity', assessment }]
  }

  private advanceCursor(id: number | null): void {
    if (id === null) return
    if (this.durableCursor !== null && id <= this.durableCursor) return
    this.durableCursor = id
  }

  private clearDraftEffect(): ConversationTurnEffect[] {
    const hadDraft = this.draftId !== null || this.draftText.length > 0
    this.draftId = null
    this.nextSeq = 0
    this.draftText = ''
    return hadDraft ? [{ type: 'clearDraft' }] : []
  }
}
