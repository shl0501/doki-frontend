import assert from 'node:assert/strict'
import test from 'node:test'

import { ConversationTurnState } from './conversationTurnState.ts'

// iOS ConversationTurnStateTests 미러

const envelope = (id, event) => ({ id, event })
const accepted = (id, jobId = 'job', attempt = 1) =>
  envelope(id, { type: 'accepted', accepted: { generationJobId: jobId, attempt, executionMode: 'inline' } })
const delta = (seq, text, draftId = 'd1') =>
  envelope(null, { type: 'draft_delta', delta: { generationJobId: 'job', attempt: 1, draftId, seq, text } })

test('accepted 는 신원을 묶고 재수신은 멱등이다', () => {
  const state = new ConversationTurnState()
  assert.deepEqual(state.reduce(accepted(1)), [
    { type: 'accepted', jobId: 'job', attempt: 1, executionMode: 'inline' },
  ])
  assert.deepEqual(state.reduce(accepted(1)), [])
  assert.equal(state.durableCursor, 1)
})

test('초안 seq 와 reset', () => {
  const state = new ConversationTurnState()
  state.reduce(accepted(1))
  assert.deepEqual(state.reduce(delta(0, 'A')), [{ type: 'appendDraft', delta: 'A', complete: 'A' }])
  assert.deepEqual(state.reduce(delta(0, 'A')), [])
  assert.deepEqual(state.reduce(delta(1, 'B')), [{ type: 'appendDraft', delta: 'B', complete: 'AB' }])
  const reset = envelope(null, {
    type: 'draft_reset',
    reset: { attempt: 1, discardedDraftId: 'd1', reasonCode: 'GENERATION_RETRY' },
  })
  assert.deepEqual(state.reduce(reset), [{ type: 'clearDraft' }])
  assert.equal(state.draftId, null)
})

test('초안 seq 건너뜀은 복구로 간다', () => {
  const state = new ConversationTurnState()
  state.reduce(accepted(1))
  state.reduce(delta(0, 'a'))
  assert.deepEqual(state.reduce(delta(3, 'z')), [{ type: 'clearDraft' }])
  assert.equal(state.needsRecovery, true)
})

test('output_ready 는 한 번만 commit 하고 failed 는 초안을 지운다', () => {
  const state = new ConversationTurnState()
  state.reduce(accepted(1))
  state.reduce(delta(0, 'hi'))
  state.reduce(envelope(2, { type: 'sentence', sentence: { generationJobId: 'job', attempt: 1, text: 'hi' } }))
  const ready = envelope(3, {
    type: 'output_ready',
    ready: { generationJobId: 'job', attempt: 1, turnNo: 1, segments: [{ segmentId: 's1', text: 'hi' }] },
  })
  assert.deepEqual(state.reduce(ready), [{ type: 'commit', segments: ['hi'] }])
  assert.equal(state.draftId, null)
  assert.equal(state.draftText, '')
  assert.deepEqual(state.reduce(ready), [])
  assert.equal(state.phase, 'succeeded')

  const failedState = new ConversationTurnState()
  failedState.reduce(accepted(1))
  failedState.reduce(delta(0, 'x'))
  const failed = envelope(4, { type: 'failed', failure: { errorCode: 'PROVIDER_TIMEOUT', retryable: true } })
  assert.deepEqual(failedState.reduce(failed), [{ type: 'clearDraft' }])
  assert.equal(failedState.phase, 'failed')
  assert.equal(failedState.retryableFailure, true)
})

test('오래된 내구 id 는 무시한다', () => {
  const state = new ConversationTurnState()
  state.reduce(accepted(5))
  const older = envelope(4, {
    type: 'output_ready',
    ready: { generationJobId: 'job', attempt: 1, turnNo: 1, segments: [{ segmentId: 's1', text: 'no' }] },
  })
  assert.deepEqual(state.reduce(older), [])
  assert.equal(state.phase, 'open')
})

test('다른 jobId 의 accepted 는 복구로 간다', () => {
  const state = new ConversationTurnState()
  state.reduce(accepted(1, 'job'))
  state.reduce(delta(0, 'a'))
  assert.deepEqual(state.reduce(accepted(2, 'other')), [{ type: 'clearDraft' }])
  assert.equal(state.needsRecovery, true)
})

test('delta 와 complete 는 같은 글자를 두 번 세므로 화면은 하나만 써야 한다', () => {
  const state = new ConversationTurnState()
  state.reduce(accepted(1))
  assert.deepEqual(state.reduce(delta(0, '생')), [{ type: 'appendDraft', delta: '생', complete: '생' }])
  const effects = state.reduce(delta(1, '색은'))
  assert.deepEqual(effects, [{ type: 'appendDraft', delta: '색은', complete: '생색은' }])
  assert.ok(effects[0].complete.endsWith(effects[0].delta))
  assert.equal('생' + effects[0].complete, '생생색은')
})

test('output_ready 뒤 assessment_ready를 한 번만 호감도 효과로 낸다', () => {
  const state = new ConversationTurnState()
  state.reduce(accepted(1))
  state.reduce(envelope(2, {
    type: 'output_ready',
    ready: { generationJobId: 'job', attempt: 1, turnNo: 1, segments: [{ segmentId: 's1', text: 'hi' }] },
  }))
  const assessment = {
    generationJobId: 'job',
    attempt: 1,
    turnNo: 1,
    affinity: {
      score: 12,
      target: 50,
      rulesVersion: 'affinity-rules-v1',
      lastTurn: { turnNo: 1, turnTotal: 12, topCategory: 'CARE' },
    },
  }
  assert.deepEqual(state.reduce(envelope(3, { type: 'assessment_ready', assessment })), [
    { type: 'affinity', assessment },
  ])
  assert.equal(state.assessmentReceived, true)
  assert.deepEqual(state.reduce(envelope(3, { type: 'assessment_ready', assessment })), [])
})
