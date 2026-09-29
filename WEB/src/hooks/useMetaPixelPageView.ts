import { useEffect, useRef } from 'react'
import { useLocation } from 'react-router-dom'

declare global {
  interface Window {
    fbq?: (...args: unknown[]) => void
  }
}

/**
 * SPA 화면 전환마다 Meta 픽셀 PageView 를 보낸다.
 *
 * 첫 화면의 PageView 는 index.html 의 픽셀 코드가 이미 보냈으므로 건너뛴다.
 * 픽셀을 불러오지 않는 환경(로컬 개발)에서는 `window.fbq` 가 없어서 아무것도 하지 않는다.
 */
export function useMetaPixelPageView(): void {
  const { pathname } = useLocation()
  const isFirst = useRef(true)

  useEffect(() => {
    if (isFirst.current) {
      isFirst.current = false
      return
    }
    window.fbq?.('track', 'PageView')
  }, [pathname])
}
