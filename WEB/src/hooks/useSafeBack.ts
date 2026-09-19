import { useCallback } from 'react'
import { useLocation, useNavigate } from 'react-router-dom'
import { backFallbackPath, hasInAppHistory } from '../domain/navigation'

/**
 * 앱 안의 이전 엔트리가 있으면 실제 뒤로가기를 하고, 직접 링크라면 의미상 부모 화면으로 간다.
 * fallback 이동은 replace라서 `상세 → 부모 → 브라우저 뒤로 → 상세` 왕복을 만들지 않는다.
 */
export function useSafeBack(explicitFallback?: string): () => void {
  const navigate = useNavigate()
  const { pathname } = useLocation()

  return useCallback(() => {
    if (hasInAppHistory(window.history.state)) {
      navigate(-1)
      return
    }
    navigate(explicitFallback ?? backFallbackPath(pathname), { replace: true })
  }, [explicitFallback, navigate, pathname])
}
