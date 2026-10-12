import assert from 'node:assert/strict'
import test from 'node:test'

import { earlyPickText } from './earlyPickText.ts'

test('첫 문장이 끝나고 다음 글자가 오면 그 문장을 보낸다', () => {
  assert.equal(earlyPickText('와 진짜요? 축하해'), '와 진짜요?')
})

test('문장 끝 표시만 오고 다음 글자가 아직이면 기다린다', () => {
  assert.equal(earlyPickText('와 정말 진짜요?'), null)
  assert.equal(earlyPickText('와 정말 진짜요?!'), null)
  assert.equal(earlyPickText('와 정말 진짜요?! 대'), '와 정말 진짜요?!')
})

test('첫 문장이 너무 짧으면 다음 문장까지 붙인다', () => {
  assert.equal(earlyPickText('헐! 그게 무슨'), null)
  assert.equal(earlyPickText('헐! 그게 무슨 말이야? 나'), '헐! 그게 무슨 말이야?')
})

test('말줄임과 물결도 문장 끝으로 본다', () => {
  assert.equal(earlyPickText('음… 그건 좀 아쉽네~ 그래도'), '음… 그건 좀 아쉽네~')
})
