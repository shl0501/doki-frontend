import assert from 'node:assert/strict'
import test from 'node:test'

import {
  DialogueGeneration,
  DialoguePacing,
  DialogueSentenceBuffer,
  DialogueTurnHistory,
  sentencesIn,
} from './dialogueSentenceBuffer.ts'
import { DialogueSubtitleTurn } from './dialogueSubtitleTurn.ts'

// iOS DialogueSentenceBufferTests 미러

test('종결 부호 뒤 공백에서 나눈다', () => {
  assert.deepEqual(sentencesIn('안녕! 반가워. 잘 지냈어?'), ['안녕!', '반가워.', '잘 지냈어?'])
})

test('연속 부호는 같은 문장에 둔다', () => {
  assert.deepEqual(sentencesIn('정말?! 그랬구나!! 다음에 보자.'), ['정말?!', '그랬구나!!', '다음에 보자.'])
})

test('보통 공백과 소수점에서는 나누지 않는다', () => {
  assert.deepEqual(sentencesIn('가격은 3.14 정도야. 괜찮아'), ['가격은 3.14 정도야.', '괜찮아'])
})

test('스트리밍은 경계를 기다리고 finish 에서 꼬리를 보존한다', () => {
  const buffer = new DialogueSentenceBuffer()
  assert.deepEqual(buffer.append('첫 문장이야!'), [])
  assert.equal(buffer.current, '첫 문장이야!')
  assert.deepEqual(buffer.append(' 다음'), ['첫 문장이야!'])
  assert.equal(buffer.current, '다음')
  assert.deepEqual(buffer.finish(), ['다음'])
  assert.equal(buffer.current, '')
})

test('자막 턴은 자기 임시 메시지만 지운다', () => {
  const turn = new DialogueSubtitleTurn()
  turn.recordDisplayed(10, '첫 문장이야.')
  turn.recordDisplayed(12, '둘째 문장이야.')
  assert.deepEqual(turn.cancel(), [10, 12])
  assert.deepEqual(turn.displayed, [])
})

test('정본이 같으면 교체하지 않는다', () => {
  const turn = new DialogueSubtitleTurn()
  turn.recordDisplayed(10, '첫 문장이야.')
  turn.recordDisplayed(12, '둘째 문장이야.')
  assert.deepEqual(turn.reconciliation(['첫 문장이야.', '둘째 문장이야.']), { removeIDs: [], appendTexts: [] })
})

test('정본이 다르면 추적 중인 메시지만 교체한다', () => {
  const turn = new DialogueSubtitleTurn()
  turn.recordDisplayed(10, '초안 문장.')
  turn.recordDisplayed(12, '다른 메시지 뒤의 초안.')
  assert.deepEqual(turn.reconciliation(['서버 정본 문장.']), {
    removeIDs: [10, 12],
    appendTexts: ['서버 정본 문장.'],
  })
})

test('빈 정본은 추적 중인 초안 버블을 전부 지운다', () => {
  const turn = new DialogueSubtitleTurn()
  turn.recordDisplayed(20, '버려질 초안.')
  turn.recordDisplayed(22, '다른 메시지 뒤의 초안.')
  assert.deepEqual(turn.reconciliation([]), { removeIDs: [20, 22], appendTexts: [] })
})

test('턴 이력은 현재 턴의 사용자·캐릭터 버블만 든다', () => {
  const history = new DialogueTurnHistory()
  history.beginTurn()
  history.record(1)
  history.record(2)
  history.record(3)
  assert.deepEqual(history.messageIDs, [1, 2, 3])
  history.beginTurn()
  history.record(4)
  history.record(5)
  assert.deepEqual(history.messageIDs, [4, 5])
})

test('턴 이력은 버려진 초안 버블을 ID 로 지운다', () => {
  const history = new DialogueTurnHistory()
  history.beginTurn()
  history.record(10)
  history.record(11)
  history.record(12)
  history.remove([10, 12])
  assert.deepEqual(history.messageIDs, [11])
})

test('캐릭터 초안을 버려도 사용자 버블은 턴 이력에 남는다', () => {
  const history = new DialogueTurnHistory()
  const turn = new DialogueSubtitleTurn()
  history.beginTurn()
  history.record(1)
  history.record(2)
  history.record(3)
  turn.recordDisplayed(2, '버려질 첫 초안.')
  turn.recordDisplayed(3, '버려질 둘째 초안.')
  history.remove(turn.cancel())
  assert.deepEqual(history.messageIDs, [1])
})

test('문장 끝에서 읽기 좋은 쉼을 더한다', () => {
  const ordinary = DialoguePacing.revealInterval('가', null, true, 20)
  const sentenceEnd = DialoguePacing.revealInterval('!', null, true, 20)
  assert.ok(Math.abs(sentenceEnd - ordinary - 0.35) < 0.001)
})

test('확정 경계에서만 한 번 쉰다', () => {
  const ordinary = DialoguePacing.revealInterval('가', null, true, 20)
  const decimal = DialoguePacing.revealInterval('.', '1', false, 20)
  const firstEnder = DialoguePacing.revealInterval('?', '!', false, 20)
  const finalEnder = DialoguePacing.revealInterval('!', ' ', false, 20)
  assert.ok(Math.abs(decimal - ordinary) < 0.001)
  assert.ok(Math.abs(firstEnder - ordinary) < 0.001)
  assert.ok(Math.abs(finalEnder - ordinary - 0.35) < 0.001)
})

test('세그먼트는 문장 경계로 다시 정규화된다', () => {
  assert.deepEqual(sentencesIn(['첫 문장이야. 둘째 문장이야!', ' 마지막이야?']), [
    '첫 문장이야.',
    '둘째 문장이야!',
    '마지막이야?',
  ])
})

test('오프닝 세대는 사용자가 턴을 시작하면 효과를 거부한다', () => {
  const generation = new DialogueGeneration()
  const opening = generation.token
  generation.invalidate()
  assert.equal(generation.accepts(opening), false)
  assert.equal(generation.accepts(generation.token), true)
})
