import { useCallback } from 'react'
import { useLocation, useNavigate } from 'react-router-dom'
import { useAudienceStore } from '../stores/audienceStore'
import { useAuthStore } from '../stores/authStore'

/**
 * ADULT 항목의 흐림 여부와, 잠긴 것을 눌렀을 때의 목적지.
 *
 * 게스트는 로그인으로 보낸다(성인 자격은 회원에게만 귀속된다). 회원은 접속 지역에 따라
 * 본인인증(국내)·"18세 이상" 확인 시트(해외)·"이 지역에서는 볼 수 없어요"(차단 지역)로 간다.
 * 본인인증·로그인은 마치면 보던 화면으로 돌아온다.
 *
 * onCleared: 자기 신고로 풀렸을 때 부를 것(보던 화면 다시 불러오기). 흐림은 저장소가 알아서 풀린다.
 */
export function useAdultLock() {
  const adultVerified = useAudienceStore((state) => state.adultVerified)
  const adultGate = useAudienceStore((state) => state.adultGate)
  const isMember = useAuthStore((state) => state.status === 'member')
  const signOut = useAuthStore((state) => state.signOut)
  const navigate = useNavigate()
  const location = useLocation()

  const isAdultLocked = useCallback(
    (rating?: string | null) => rating === 'ADULT' && !adultVerified,
    [adultVerified],
  )

  // onClick 에 그대로 꽂히는 곳이 있어 이벤트가 들어올 수 있다 — 함수일 때만 쓴다.
  const requestAdultVerification = useCallback((onCleared?: unknown) => {
    const returnTo = `${location.pathname}${location.search}`
    if (isMember) {
      if (adultGate === 'self_declare' || adultGate === 'blocked' || adultGate === 'underage') {
        useAudienceStore.getState().openGatePrompt(
          adultGate,
          typeof onCleared === 'function' ? (onCleared as () => void) : undefined,
        )
        return
      }
      navigate(`/identity-verification?returnTo=${encodeURIComponent(returnTo)}`)
      return
    }
    // 게스트 세션을 접어야 로그인 화면이 선다(GuestGate 와 같은 순서) —
    // 세션이 남아 있으면 /login 이 곧바로 되돌려 보낸다.
    signOut()
    navigate('/login', { state: { from: returnTo } })
  }, [adultGate, isMember, location.pathname, location.search, navigate, signOut])

  return { adultVerified, adultGate, isAdultLocked, requestAdultVerification }
}
