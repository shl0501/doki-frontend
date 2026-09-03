import assert from 'node:assert/strict'
import test from 'node:test'

import { StreamTextPacer } from './streamTextPacer.ts'

const sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms))

// iOS DialogueSentenceBufferTests.testPacerPreservesSentencePauseAcrossSeparateAppendCalls 포팅
test('문장 끝 쉼은 append 가 나뉘어 와도 보존된다', async () => {
  const reveals = []
  const pacer = new StreamTextPacer((letter) => reveals.push({ letter, time: performance.now() }), {
    baseRate: 1000,
    catchUpThreshold: 10_000,
  })

  pacer.append('끝!')
  while (!reveals.some((r) => r.letter === '!')) await sleep(5)

  pacer.append(' 다음')
  pacer.finishInput()
  await pacer.drain()

  const punctuation = reveals.find((r) => r.letter === '!')?.time
  const boundarySpace = reveals.find((r) => r.letter === ' ')?.time
  assert.ok(punctuation !== undefined && boundarySpace !== undefined, '문장 경계 글자가 모두 노출되어야 한다')
  assert.ok(boundarySpace - punctuation >= 300, `경계 앞 쉼 ${boundarySpace - punctuation}ms`)
  assert.deepEqual(reveals.map((r) => r.letter).join(''), '끝! 다음')
})

test('글자 단위로 첫 글자가 즉시 나가고 속도는 전송 종료 뒤 한 번만 잠긴다', async () => {
  const reveals = []
  const pacer = new StreamTextPacer((letter) => reveals.push(letter), { baseRate: 200, catchUpThreshold: 10 })
  pacer.append('안녕하세요')
  await sleep(2)
  assert.equal(reveals[0], '안', '첫 글자는 도착 즉시 나간다')
  pacer.append(' 반갑습니다 오늘도 좋은 하루')
  pacer.finishInput()
  await pacer.drain()
  assert.equal(reveals.join(''), '안녕하세요 반갑습니다 오늘도 좋은 하루')
})

test('reset 뒤 다시 append 하면 새 epoch 으로 돈다', async () => {
  const reveals = []
  const pacer = new StreamTextPacer((letter) => reveals.push(letter), { baseRate: 1000 })
  pacer.append('버릴 글')
  pacer.reset()
  pacer.append('새 글')
  pacer.finishInput()
  await pacer.drain()
  assert.ok(reveals.join('').endsWith('새 글'))
})
