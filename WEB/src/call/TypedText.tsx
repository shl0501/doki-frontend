import { useEffect, useState } from 'react'

/**
 * 글자를 하나씩 떨어뜨려 보여 준다 — iOS `TypedText` 대응.
 *
 * 문장부호에서 한 박자 쉰다. 고르게 흐르면 기계가 찍어 내는 것처럼 읽히는데, 쉼표와 마침표에서
 * 멈추면 말하는 리듬이 생긴다. 글자별 가변 pause 라 CSS `steps()` 로는 못 하고 JS 타이머로 돈다.
 *
 * `isActive` 가 아닌 동안은 빈 채로 대기 — 보이는 순간 처음부터 친다(옆 장에서 연출이 먼저 돌아
 * 버리는 것을 막는다). 보이지 않는 전체 텍스트를 겹쳐 두어 글자가 늘어도 줄이 흔들리지 않는다.
 */
interface TypedTextProps {
  text: string
  /** 글자당 초(기본 0.038). */
  perCharacter?: number
  /** 시작 전 대기(초, 기본 0.12). */
  startDelay?: number
  isActive?: boolean
  className?: string
}

/** 이 글자 뒤에 더 쉬는 시간(초). */
function pauseAfter(ch: string): number {
  switch (ch) {
    case ',':
      return 0.095
    case '.':
      return 0.17
    case '?':
      return 0.21
    case '!':
      return 0.19
    case '…':
      return 0.25
    default:
      return 0
  }
}

export function TypedText({ text, perCharacter = 0.038, startDelay = 0.12, isActive = true, className }: TypedTextProps) {
  const [shown, setShown] = useState(0)
  const chars = Array.from(text)

  useEffect(() => {
    let cancelled = false
    let timer: number | null = null
    setShown(0)
    if (!isActive) return

    let index = 0
    const step = () => {
      if (cancelled) return
      if (index >= chars.length) return
      const ch = chars[index]
      index += 1
      setShown(index)
      timer = window.setTimeout(step, (perCharacter + pauseAfter(ch)) * 1000)
    }
    timer = window.setTimeout(step, startDelay * 1000)
    return () => {
      cancelled = true
      if (timer !== null) window.clearTimeout(timer)
    }
    // chars 는 text 에서 파생된다.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [text, isActive, perCharacter, startDelay])

  return (
    <span className={`typed-text${className ? ` ${className}` : ''}`} style={{ position: 'relative', display: 'block' }}>
      <span aria-hidden="true" style={{ visibility: 'hidden' }}>
        {text}
      </span>
      <span style={{ position: 'absolute', inset: 0 }}>{chars.slice(0, shown).join('')}</span>
    </span>
  )
}
