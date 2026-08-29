import { useState } from 'react'
import './Avatar.css'

/**
 * 원형 아바타. DESIGN.md §2.4.
 *
 * 사진이 없거나 실패하면 **검게 둔다.** iOS 도 같은 결론이었다 — 색 그라데이션에 이름
 * 첫 글자를 얹으면 그게 완성된 디자인처럼 보여서 사진으로 바뀌는 순간 화면이 튄다.
 * 다만 아바타는 작아서 완전히 비면 자리를 못 알아보므로 아주 옅은 채움만 남긴다.
 */
interface AvatarProps {
  url?: string | null
  name?: string
  size?: number
  /** 온-이미지에 놓일 때 흰 테두리. DESIGN.md 2.4 */
  ring?: 'none' | 'white' | 'romance' | 'border'
  className?: string
}

export function Avatar({ url, name, size = 40, ring = 'none', className }: AvatarProps) {
  const [failed, setFailed] = useState(false)
  const showImage = Boolean(url) && !failed

  return (
    <div
      className={`avatar avatar--ring-${ring}${className ? ` ${className}` : ''}`}
      style={{ width: size, height: size }}
    >
      {showImage ? (
        <img src={url ?? undefined} alt={name ?? ''} onError={() => setFailed(true)} />
      ) : (
        <span className="avatar__initial" style={{ fontSize: Math.max(size * 0.36, 10) }}>
          {name ? name.slice(0, 1) : ''}
        </span>
      )}
    </div>
  )
}
