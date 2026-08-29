import { useEffect, useRef, useState } from 'react'
import './HeartBurst.css'

/**
 * 좋아요 연출. DESIGN.md §2.6 / iOS `HeartBurstEffect`.
 *
 * ① 중앙 큰 하트가 팝인 → 우상단으로 날아가며 페이드아웃(~0.9s)
 * ② 작은 하트 8~11개가 하단 우측에서 위로 흩날림(각자 랜덤 크기·회전·궤적, ~0.9~1.5s)
 *
 * **진입 시 자동재생 금지** — `trigger` 가 0 에서 올라갈 때만 생성한다.
 * 첫 렌더의 값은 기준선으로만 기억하고 연출하지 않는다.
 */
interface Flyer {
  key: number
  startX: number
  driftX: number
  rise: number
  size: number
  rotate: number
  delay: number
  duration: number
}

interface HeartBurstProps {
  trigger: number
}

let nextKey = 1

export function HeartBurst({ trigger }: HeartBurstProps) {
  const [centers, setCenters] = useState<number[]>([])
  const [flyers, setFlyers] = useState<Flyer[]>([])
  const seen = useRef(trigger)

  useEffect(() => {
    if (trigger === seen.current) return
    seen.current = trigger

    const centerKey = nextKey++
    setCenters((prev) => [...prev, centerKey])
    window.setTimeout(() => {
      setCenters((prev) => prev.filter((key) => key !== centerKey))
    }, 950)

    const count = 8 + Math.floor(Math.random() * 4)
    const batch: Flyer[] = Array.from({ length: count }, () => ({
      key: nextKey++,
      startX: -16 + Math.random() * 32,
      driftX: -170 + Math.random() * 260,
      rise: 340 + Math.random() * 220,
      size: 14 + Math.random() * 20,
      rotate: -40 + Math.random() * 80,
      delay: Math.random() * 0.18,
      duration: 0.9 + Math.random() * 0.6,
    }))
    setFlyers((prev) => [...prev, ...batch])
    const keys = new Set(batch.map((flyer) => flyer.key))
    window.setTimeout(() => {
      setFlyers((prev) => prev.filter((flyer) => !keys.has(flyer.key)))
    }, 1800)
  }, [trigger])

  if (centers.length === 0 && flyers.length === 0) return null

  return (
    <div className="heart-burst" aria-hidden="true">
      {centers.map((key) => (
        <span key={key} className="heart-burst__center ms ms--fill">
          favorite
        </span>
      ))}
      <div className="heart-burst__field">
        {flyers.map((flyer) => (
          <span
            key={flyer.key}
            className="heart-burst__flyer ms ms--fill"
            style={
              {
                fontSize: flyer.size,
                '--start-x': `${flyer.startX}px`,
                '--drift-x': `${flyer.driftX}px`,
                '--rise': `${flyer.rise}px`,
                '--rot': `${flyer.rotate}deg`,
                animationDelay: `${flyer.delay}s`,
                animationDuration: `${flyer.duration}s`,
              } as React.CSSProperties
            }
          >
            favorite
          </span>
        ))}
      </div>
    </div>
  )
}
