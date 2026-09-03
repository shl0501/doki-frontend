import assert from 'node:assert/strict'
import test from 'node:test'

import { cellHeightFor, placeShortestColumn } from './masonry.ts'

test('칸 높이는 width/ratio*0.82 를 반올림하고 비율을 [0.45, 1.6] 에 가둔다', () => {
  assert.equal(cellHeightFor(9 / 16, 100), Math.round((100 / (9 / 16)) * 0.82))
  assert.equal(cellHeightFor(null, 100), cellHeightFor(9 / 16, 100))
  assert.equal(cellHeightFor(0.1, 100), cellHeightFor(0.45, 100))
  assert.equal(cellHeightFor(5, 100), cellHeightFor(1.6, 100))
})

test('다음 칸은 지금까지 가장 짧은 열에 들어간다', () => {
  const items = [
    { id: 1, r: 0.5 }, // tall
    { id: 2, r: 1.6 }, // short
    { id: 3, r: 1.6 },
    { id: 4, r: 1.6 }, // 가장 짧은 열(2번째)로
    { id: 5, r: 1.6 },
  ]
  const layout = placeShortestColumn(items, { cellWidth: 100, ratioOf: (it) => it.r })
  assert.deepEqual(
    layout.columns.map((column) => column.map((cell) => cell.item.id)),
    [[1], [2, 4], [3, 5]],
  )
})

test('append-only — 뒤에 항목을 붙여도 앞 배치가 바뀌지 않는다', () => {
  const ratio = (it) => it.r
  const base = [
    { id: 1, r: 0.6 },
    { id: 2, r: 1.0 },
    { id: 3, r: 0.5 },
    { id: 4, r: 1.2 },
  ]
  const before = placeShortestColumn(base, { cellWidth: 120, ratioOf: ratio })
  const after = placeShortestColumn([...base, { id: 5, r: 0.9 }, { id: 6, r: 1.5 }], { cellWidth: 120, ratioOf: ratio })
  for (let column = 0; column < 3; column += 1) {
    const prefix = after.columns[column].slice(0, before.columns[column].length)
    assert.deepEqual(prefix, before.columns[column])
  }
})
