/**
 * "1.2.3" 꼴을 자리별 숫자로 비교한다 — iOS `ForceUpdateView.compare(_:isOlderThan:)` 그대로.
 * 자리 수가 다르면 없는 자리는 0 으로 본다("1.2" == "1.2.0"). 숫자가 아닌 자리는 0.
 */
export function isOlderThan(version: string, other: string): boolean {
  const a = version.split('.').map((part) => Number.parseInt(part, 10) || 0)
  const b = other.split('.').map((part) => Number.parseInt(part, 10) || 0)
  const length = Math.max(a.length, b.length)
  for (let index = 0; index < length; index += 1) {
    const lhs = index < a.length ? a[index] : 0
    const rhs = index < b.length ? b[index] : 0
    if (lhs !== rhs) return lhs < rhs
  }
  return false
}

/**
 * 지금 빌드가 최소 지원 버전보다 낮은가(iOS `ForceUpdateView.isUpdateRequired`).
 * 최소 버전이 비어 있으면(서버 설정 없음) 게이트 없음.
 */
export function isUpdateRequired(current: string, minimum: string): boolean {
  if (!minimum || minimum.trim().length === 0) return false
  return isOlderThan(current, minimum.trim())
}
