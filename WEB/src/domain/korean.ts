/**
 * iOS `KoreanParticle.swift` 이식.
 *
 * 캐릭터 이름은 서버가 주는 값이라 "유이"처럼 받침이 없을 수도, "한소민"처럼 있을 수도 있다.
 * 문장에 조사를 박아 두면 한쪽이 반드시 틀린다 — "유이이 먼저 전화를 걸어요"가 그 예다.
 *
 *     withParticle('유이', '이', '가')    // '유이가'
 *     withParticle('한소민', '이', '가')  // '한소민이'
 */
export function withParticle(word: string, withFinal: string, withoutFinal: string): string {
  const last = word.codePointAt(word.length - 1)
  if (last === undefined) return word
  // 한글 음절 영역 밖(영문·숫자 등)은 판단할 근거가 없다. 받침 없는 쪽이 덜 어색하다.
  if (last < 0xac00 || last > 0xd7a3) return word + withoutFinal
  // 음절 = ((초성 * 21) + 중성) * 28 + 종성. 나머지가 0이면 종성이 없다.
  return word + ((last - 0xac00) % 28 === 0 ? withoutFinal : withFinal)
}

/** "1,000" 처럼 세 자리마다 끊는다 (Swift `Int.formatted()` 기본 동작). */
export function formatNumber(value: number): string {
  return value.toLocaleString('ko-KR')
}
