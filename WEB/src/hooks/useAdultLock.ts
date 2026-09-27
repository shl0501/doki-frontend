import { useCallback } from 'react'
import { useLocation, useNavigate } from 'react-router-dom'
import { useAudienceStore } from '../stores/audienceStore'
import { useAuthStore } from '../stores/authStore'

/**
 * ADULT 항목의 흐림 여부와, 잠긴 것을 눌렀을 때의 목적지.
 *
 * 회원은 성인인증으로, 게스트는 로그인으로 보낸다(본인인증은 회원에게만 귀속된다).
 * 어느 쪽이든 마치면 보던 화면으로 돌아온다.
 */
export function useAdultLock() {
  const adultVerified = useAudienceStore((state) => state.adultVerified)
  const isMember = useAuthStore((state) => state.status === 'member')
  const signOut = useAuthStore((state) => state.signOut)
  const navigate = useNavigate()
  const location = useLocation()

  const isAdultLocked = useCallback(
    (rating?: string | null) => rating === 'ADULT' && !adultVerified,
    [adultVerified],
  )

  const requestAdultVerification = useCallback(() => {
    const returnTo = `${location.pathname}${location.search}`
    if (isMember) {
      navigate(`/identity-verification?returnTo=${encodeURIComponent(returnTo)}`)
      return
    }
    // 게스트 세션을 접어야 로그인 화면이 선다(GuestGate 와 같은 순서) —
    // 세션이 남아 있으면 /login 이 곧바로 되돌려 보낸다.
    signOut()
    navigate('/login', { state: { from: returnTo } })
  }, [isMember, location.pathname, location.search, navigate, signOut])

  return { adultVerified, isAdultLocked, requestAdultVerification }
}
