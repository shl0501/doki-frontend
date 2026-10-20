import assert from 'node:assert/strict'
import test from 'node:test'
import { applyAttendanceClaim, attendanceCells, parseAttendance, parseAttendanceClaim } from './attendance.ts'

const REWARDS = [10, 10, 20, 20, 30, 30, 50]

test('출석 상태를 읽는다', () => {
  assert.deepEqual(
    parseAttendance({ enabled: true, rewards: REWARDS, checked_today: false, today_day: 3, today_reward: 20, streak: 2, credit_balance: 340 }),
    { rewards: REWARDS, checkedToday: false, todayDay: 3, todayReward: 20, streak: 2, creditBalance: 340 },
  )
  // today_reward 가 빠지면 보상표에서 읽는다.
  assert.equal(parseAttendance({ enabled: true, rewards: REWARDS, today_day: 7 }).todayReward, 50)
})

test('꺼졌거나 깨진 응답은 카드를 숨긴다(null)', () => {
  assert.equal(parseAttendance({ enabled: false, rewards: REWARDS, today_day: 1 }), null)
  assert.equal(parseAttendance({ rewards: REWARDS, today_day: 1 }), null)
  assert.equal(parseAttendance({ enabled: true, rewards: [], today_day: 1 }), null)
  assert.equal(parseAttendance({ enabled: true, rewards: REWARDS, today_day: 0 }), null)
  assert.equal(parseAttendance({ enabled: true, rewards: REWARDS, today_day: 8 }), null)
  assert.equal(parseAttendance({ enabled: true, rewards: REWARDS }), null)
  assert.equal(parseAttendance(null), null)
  assert.equal(parseAttendance([]), null)
})

test('받은 결과를 읽는다 — 두 번째 출석은 already', () => {
  assert.deepEqual(
    parseAttendanceClaim({ granted: 20, day: 3, streak: 3, checked_today: true, already: false, credit_balance: 360 }),
    { granted: 20, day: 3, streak: 3, already: false, creditBalance: 360 },
  )
  assert.deepEqual(
    parseAttendanceClaim({ granted: 0, day: 3, streak: 3, checked_today: true, already: true, credit_balance: 360 }),
    { granted: 0, day: 3, streak: 3, already: true, creditBalance: 360 },
  )
  assert.equal(parseAttendanceClaim({ day: 3 }), null)
  assert.equal(parseAttendanceClaim(null), null)
})

test('칸: 오늘 앞은 받음, 오늘은 강조(출석했으면 받음), 뒤는 남음', () => {
  const before = parseAttendance({ enabled: true, rewards: REWARDS, checked_today: false, today_day: 3, streak: 2 })
  assert.deepEqual(attendanceCells(before).map((cell) => cell.status), ['done', 'done', 'today', 'upcoming', 'upcoming', 'upcoming', 'upcoming'])
  assert.deepEqual(attendanceCells(before).map((cell) => cell.reward), REWARDS)
  assert.deepEqual(attendanceCells(before).map((cell) => cell.day), [1, 2, 3, 4, 5, 6, 7])

  const after = applyAttendanceClaim(before, parseAttendanceClaim({ granted: 20, day: 3, streak: 3, already: false, credit_balance: 360 }))
  assert.equal(after.checkedToday, true)
  assert.equal(after.creditBalance, 360)
  assert.deepEqual(attendanceCells(after).map((cell) => cell.status), ['done', 'done', 'done', 'upcoming', 'upcoming', 'upcoming', 'upcoming'])

  // 끊겨서 1일차 — 강조 칸만 있다.
  const restart = parseAttendance({ enabled: true, rewards: REWARDS, checked_today: false, today_day: 1, streak: 0 })
  assert.deepEqual(attendanceCells(restart).map((cell) => cell.status), ['today', 'upcoming', 'upcoming', 'upcoming', 'upcoming', 'upcoming', 'upcoming'])
})
