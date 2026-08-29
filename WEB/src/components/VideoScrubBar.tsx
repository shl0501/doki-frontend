import { useRef, useState } from 'react'
import './VideoScrubBar.css'

/**
 * 쇼츠 하단의 재생 진행 막대. iOS `VideoScrubBar` 포팅.
 *
 * 평소에는 머리카락처럼 얇게 두고, 손을 대면 두꺼워지면서 시간을 보여 준다.
 * 화면을 가리지 않으면서도 잡기는 쉬워야 해서, **보이는 두께와 잡히는 두께를
 * 따로 둔다**(막대는 3px, 터치 영역은 24px).
 */
interface VideoScrubBarProps {
  current: number
  duration: number
  /** 손을 댄 순간. 재생을 멈추라고 알린다. */
  onBegin: () => void
  /** 손을 떼는 순간. 그 위치로 이동하라고 알린다. */
  onCommit: (seconds: number) => void
}

function timeLabel(seconds: number): string {
  if (!Number.isFinite(seconds) || seconds < 0) return '0:00'
  const total = Math.round(seconds)
  return `${Math.floor(total / 60)}:${String(total % 60).padStart(2, '0')}`
}

export function VideoScrubBar({ current, duration, onBegin, onCommit }: VideoScrubBarProps) {
  const [isDragging, setIsDragging] = useState(false)
  const [dragRatio, setDragRatio] = useState(0)
  const bar = useRef<HTMLDivElement | null>(null)

  const ratio =
    duration > 0 ? (isDragging ? dragRatio : Math.min(Math.max(current / duration, 0), 1)) : 0

  const ratioAt = (clientX: number): number => {
    const node = bar.current
    if (!node) return 0
    const rect = node.getBoundingClientRect()
    return Math.min(Math.max((clientX - rect.left) / Math.max(rect.width, 1), 0), 1)
  }

  return (
    <div
      className={`scrub${isDragging ? ' is-dragging' : ''}`}
      ref={bar}
      onPointerDown={(event) => {
        event.currentTarget.setPointerCapture(event.pointerId)
        setIsDragging(true)
        setDragRatio(ratioAt(event.clientX))
        onBegin()
      }}
      onPointerMove={(event) => {
        if (!isDragging) return
        setDragRatio(ratioAt(event.clientX))
      }}
      onPointerUp={(event) => {
        if (!isDragging) return
        const finalRatio = ratioAt(event.clientX)
        setIsDragging(false)
        onCommit(finalRatio * duration)
      }}
      onPointerCancel={() => {
        if (!isDragging) return
        setIsDragging(false)
        onCommit(dragRatio * duration)
      }}
    >
      <div className="scrub__track" />
      <div className="scrub__fill" style={{ width: `${ratio * 100}%` }} />
      {/* 잡고 있을 때만 손잡이를 보여 준다. 평소엔 화면을 가리지 않게 숨긴다. */}
      {isDragging && (
        <>
          <div className="scrub__handle" style={{ left: `calc(${ratio * 100}% - 7px)` }} />
          <div className="scrub__time">
            {timeLabel(dragRatio * duration)} / {timeLabel(duration)}
          </div>
        </>
      )}
    </div>
  )
}
