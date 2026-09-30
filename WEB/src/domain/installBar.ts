/**
 * 홈 화면 설치 막대를 다시 띄워도 되는지.
 *
 * 닫은 사람에게 화면을 열 때마다 다시 띄우지 않는다. 한동안 쉬었다가 한 번 더 권한다.
 */
export const INSTALL_BAR_SNOOZE_MS = 7 * 24 * 60 * 60 * 1000

const KEY = 'dokilabs.installBar.dismissedAt'

export function isSnoozed(dismissedAt: number | null, now: number): boolean {
  if (dismissedAt === null) return false
  return now - dismissedAt < INSTALL_BAR_SNOOZE_MS
}

export function parseDismissedAt(raw: string | null): number | null {
  if (!raw) return null
  const value = Number.parseInt(raw, 10)
  return Number.isFinite(value) && value > 0 ? value : null
}

export const installBar = {
  snoozed(now: number = Date.now()): boolean {
    try {
      return isSnoozed(parseDismissedAt(window.localStorage.getItem(KEY)), now)
    } catch {
      return false
    }
  },
  dismiss(now: number = Date.now()): void {
    try {
      window.localStorage.setItem(KEY, String(now))
    } catch {
      /* 저장소를 막은 브라우저 — 이번 화면에서만 닫힌다 */
    }
  },
}
