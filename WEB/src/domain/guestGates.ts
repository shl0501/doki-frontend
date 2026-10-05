/**
 * 게스트 체험 한도 — iOS `GuestCallGate`(CallMission.swift) + `GuestShortsGate`(ShortsView.swift) 대응.
 *
 * 순수 TS + localStorage. 스토어를 import 하지 않으므로 한도는 인자로 받는다(통화 한도는
 * 원격 설정 `game.guest_call_turn_limit` 가 원본이라 호출부가 넣어 준다).
 *
 * 통화: **캐릭터별도 통화별도 아니다.** 앱을 통틀어 세 마디다 — 어떤 캐릭터든 몇 번을
 * 들어오든 같은 주머니에서 나간다. 통화마다 세 마디씩 주면 캐릭터를 갈아타며 얼마든지
 * 이어 할 수 있어서 한도가 한도가 아니게 된다. 화면은 로그인한 사람과 똑같이 두고,
 * 벽은 다 쓴 그 순간에만 선다.
 *
 * 숏츠: 같은 편을 다시 봐도 한 번으로 센다. 위아래로 오가며 같은 편을 두 번 지나는 일이
 * 흔한데, 그걸 두 번으로 세면 두 편만 보고 벽을 만난다.
 */

export const GUEST_CALL_TURN_LIMIT_FALLBACK = 3
/** 원격 설정 `guest.shorts_limit` 폴백 — 읽는 쪽은 `useGuestShortsLimit()`. */
export const GUEST_SHORTS_LIMIT_FALLBACK = 3

const KEY_CALL_TURNS = 'guest.call.turnsSpent'
const KEY_SHORTS_OPENED = 'guest.shorts.opened'

/** 사파리 프라이빗 모드 등 — localStorage 가 던지면 메모리로 떨어진다. */
const memory = new Map<string, string>()

function read(key: string): string | null {
  try {
    return window.localStorage.getItem(key)
  } catch {
    return memory.get(key) ?? null
  }
}

function write(key: string, value: string | null): void {
  try {
    if (value === null) window.localStorage.removeItem(key)
    else window.localStorage.setItem(key, value)
  } catch {
    if (value === null) memory.delete(key)
    else memory.set(key, value)
  }
}

export const guestCallGate = {
  spent(): number {
    const raw = read(KEY_CALL_TURNS)
    const value = raw === null ? 0 : Number.parseInt(raw, 10)
    return Number.isFinite(value) && value > 0 ? value : 0
  },
  exhausted(limit: number = GUEST_CALL_TURN_LIMIT_FALLBACK): boolean {
    return this.spent() >= Math.max(1, limit)
  },
  spend(): void {
    write(KEY_CALL_TURNS, String(this.spent() + 1))
  },
  /** 로그인하면 셈을 지운다. 남겨 두면 계정을 만들고 들어와도 벽이 그대로 선다. */
  reset(): void {
    write(KEY_CALL_TURNS, null)
  },
}

function openedShorts(): number[] {
  const raw = read(KEY_SHORTS_OPENED)
  if (!raw) return []
  try {
    const parsed = JSON.parse(raw) as unknown
    return Array.isArray(parsed) ? parsed.filter((v): v is number => typeof v === 'number') : []
  } catch {
    return []
  }
}

export const guestShortsGate = {
  /** 이 편을 본 것으로 적고, 한도를 넘었는지 알려 준다. */
  record(id: number, limit: number = GUEST_SHORTS_LIMIT_FALLBACK): boolean {
    const seen = openedShorts()
    if (!seen.includes(id)) {
      seen.push(id)
      write(KEY_SHORTS_OPENED, JSON.stringify(seen))
    }
    return seen.length > limit
  },
  reset(): void {
    write(KEY_SHORTS_OPENED, null)
  },
}

/** 로그인·부트스트랩 성공 시 두 게이트를 함께 지운다(iOS AuthManager 네 자리). */
export function resetGuestGates(): void {
  guestCallGate.reset()
  guestShortsGate.reset()
}
