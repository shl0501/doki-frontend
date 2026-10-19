import { useEffect, useRef, useState, type ReactNode } from 'react'
import { useNavigate } from 'react-router-dom'
import { identityVerificationApi } from '../api/identityVerificationApi'
import { useAuthStore } from '../stores/authStore'
import { useAudienceStore } from '../stores/audienceStore'
import { useLocale } from '../i18n/LocaleProvider'
import { ConfirmDialog } from './ConfirmDialog'

/** 서버가 해외 자기 신고 대상으로 판정한 회원은 앱 진입 전에 연령을 확인한다.
 * 계정 전환·새로고침도 서버 기록을 조회하고, 조회 실패는 확인되지 않은 상태로 남긴다.
 * 국내 본인인증·지역별 콘텐츠 제한은 기존 서버 판정을 따른다.
 */
export function OverseasLoginAgeGate({ children }: { children: ReactNode }) {
  const status = useAuthStore((state) => state.status)
  const memberId = useAuthStore((state) => state.member?.id ?? null)
  const signOut = useAuthStore((state) => state.signOut)
  const { t } = useLocale()
  const navigate = useNavigate()
  const [attempt, setAttempt] = useState(0)
  const [declined, setDeclined] = useState(false)

  const leave = (underage = false) => {
    useAudienceStore.getState().closeGatePrompt()
    signOut()
    setDeclined(underage)
    navigate('/login', { replace: true })
  }

  if (status !== 'member') {
    return <>{children}<ConfirmDialog
      open={declined}
      title={t('adultGate.selfDeclare.lockTitle')}
      actions={[{ label: t('adultGate.ok'), cancel: true, onClick: () => setDeclined(false) }]}
    /></>
  }
  return <MemberAgeCheck
    key={`${memberId}:${attempt}`}
    memberId={memberId}
    retry={() => setAttempt((value) => value + 1)}
    leave={leave}
  >{children}</MemberAgeCheck>
}

/** 계정·재시도마다 새로 마운트해 이전 응답과 입력 상태를 섞지 않는다. */
function MemberAgeCheck({ memberId, retry, leave, children }: {
  memberId: number | null
  retry: () => void
  leave: (underage?: boolean) => void
  children: ReactNode
}) {
  const { t } = useLocale()
  const [state, setState] = useState<'checking' | 'confirm' | 'allowed' | 'error'>(memberId === null ? 'error' : 'checking')
  const [saving, setSaving] = useState(false)
  const [saveFailed, setSaveFailed] = useState(false)
  const request = useRef<AbortController | null>(null)
  const submitting = useRef(false)

  useEffect(() => {
    if (memberId === null) return
    const controller = new AbortController()
    request.current = controller
    void identityVerificationApi.me(controller.signal).then((identity) => {
      if (!controller.signal.aborted) setState(identity.adult_gate === 'self_declare' ? 'confirm' : 'allowed')
    }).catch(() => {
      if (!controller.signal.aborted) setState('error')
    })
    return () => {
      controller.abort()
      if (request.current === controller) request.current = null
    }
  }, [memberId])

  const confirm = async () => {
    const controller = request.current
    if (submitting.current || !controller || controller.signal.aborted) return
    submitting.current = true
    setSaving(true)
    setSaveFailed(false)
    try {
      const result = await identityVerificationApi.selfDeclareAdult(controller.signal)
      const current = useAuthStore.getState()
      if (controller.signal.aborted || current.status !== 'member' || current.member?.id !== memberId) return
      // 지역 이동·정책 변경으로 잠금이 남으면 성공으로 취급하지 않는다.
      if (result.adult_gate !== null) throw new Error('Age confirmation was not accepted')
      useAudienceStore.getState().markAdultVerified()
      setState('allowed')
    } catch {
      if (!controller.signal.aborted) setSaveFailed(true)
    } finally {
      if (!controller.signal.aborted) {
        submitting.current = false
        setSaving(false)
      }
    }
  }

  if (state === 'allowed') return children

  return (
    <div className="app-canvas center" data-theme="dark" aria-busy={state === 'checking' || saving}>
      {state === 'checking' ? <div role="status" aria-live="polite">
        <div className="spinner" />
        <p>{t('loginAge.checking')}</p>
      </div> : <ConfirmDialog
        open
        title={t('adultGate.selfDeclare.title')}
        message={state === 'error' || saveFailed ? t('adultGate.failed') : t('adultGate.selfDeclare.message')}
        actions={state === 'error' ? [
          { label: t('loginAge.retry'), onClick: retry },
          { label: t('loginAge.cancel'), cancel: true, onClick: () => leave() },
        ] : [
          { label: saving ? t('loginAge.saving') : t('adultGate.yes'), disabled: saving, onClick: () => { void confirm() } },
          { label: t('adultGate.no'), disabled: saving, cancel: true, onClick: () => leave(true) },
        ]}
      />}
    </div>
  )
}
