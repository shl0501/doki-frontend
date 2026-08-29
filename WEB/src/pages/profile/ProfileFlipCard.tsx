import { useEffect, useState } from 'react'
import { Icon } from '../../components/Icon'

/**
 * 3D 플립 소개 카드. iOS `ProfileFlipCard` 대응(345×560, radius 26).
 *
 * 앞면 = 사진, 뒷면 = 소개글. `rotateY` + `backface-visibility: hidden` 두 장을 겹친다.
 * 등장할 때 105° 에서 0° 로 돌아오며 커지는 것도 iOS 와 같다.
 */
interface ProfileFlipCardProps {
  name: string
  description: string
  photoUrl: string | null
  onClose: () => void
}

export function ProfileFlipCard({ name, description, photoUrl, onClose }: ProfileFlipCardProps) {
  const [shown, setShown] = useState(false)
  const [flipped, setFlipped] = useState(false)

  useEffect(() => {
    const id = window.requestAnimationFrame(() => setShown(true))
    return () => window.cancelAnimationFrame(id)
  }, [])

  useEffect(() => {
    const onKey = (event: KeyboardEvent) => {
      if (event.key === 'Escape') onClose()
    }
    window.addEventListener('keydown', onKey)
    return () => window.removeEventListener('keydown', onKey)
  }, [onClose])

  return (
    <div className="flipcard-root">
      <button type="button" className="flipcard-scrim" aria-label="닫기" onClick={onClose} />

      <div className="flipcard-stage">
        <div
          className="flipcard"
          style={{
            transform: `rotateY(${flipped ? 180 : 0}deg) rotateY(${shown ? 0 : 105}deg) scale(${
              shown ? 1 : 0.82
            })`,
            opacity: shown ? 1 : 0,
          }}
          onClick={() => setFlipped((value) => !value)}
          role="button"
          tabIndex={0}
          onKeyDown={(event) => {
            if (event.key === 'Enter' || event.key === ' ') setFlipped((value) => !value)
          }}
        >
          <div className="flipcard__face flipcard__face--photo">
            {photoUrl ? <img src={photoUrl} alt={name} /> : <div className="flipcard__blank" />}
            <div className="flipcard__scrim" />
            <div className="flipcard__caption">
              <h2>{name}</h2>
              <p>
                <Icon name="touch_app" size={13} filled />
                탭하여 소개 보기
              </p>
            </div>
          </div>

          <div className="flipcard__face flipcard__face--intro">
            <div className="flipcard__intro-title">
              <Icon name="auto_awesome" size={14} filled />
              프로필 소개
            </div>
            <div className="flipcard__intro-body">{description}</div>
            <div className="flipcard__intro-hint">
              <Icon name="autorenew" size={13} />
              탭하면 카드가 뒤집혀요
            </div>
          </div>
        </div>
      </div>

      <button type="button" className="flipcard-close icon-btn" aria-label="닫기" onClick={onClose}>
        <Icon name="close" size={16} bold />
      </button>
    </div>
  )
}
