/**
 * 국내 휴대폰 번호. 서버의 `normalize_phone` 과 같은 규칙이다 — 둘이 어긋나면 화면은
 * "보너스를 드려요"라고 하는데 서버는 번호로 보지 않는 일이 생긴다.
 */
export function normalizePhone(raw: string): string | null {
  let digits = raw.replace(/\D/g, '')
  if (digits.startsWith('82') && (digits.length === 11 || digits.length === 12)) {
    digits = `0${digits.slice(2)}`
  }
  return /^01[016789]\d{7,8}$/.test(digits) ? digits : null
}

/** 가운데를 가린 번호. 010-****-5678 */
export function maskPhone(digits: string): string {
  const tail = digits.slice(-4)
  const head = digits.slice(0, 3)
  return `${head}-****-${tail}`
}
