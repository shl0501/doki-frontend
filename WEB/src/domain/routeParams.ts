/**
 * 주소의 캐릭터 id를 숫자로 바꾼다. 양의 정수 문자열(앞자리 0 없음)이면서 안전한 정수 범위일 때만
 * 받는다. `parseInt`처럼 '2abc'를 2로 읽으면 없는 주소가 다른 캐릭터로 열린다.
 */
export function parseCharacterId(value: string | undefined): number | null {
  if (value === undefined || !/^[1-9][0-9]*$/.test(value)) return null
  const id = Number(value)
  return Number.isSafeInteger(id) ? id : null
}
