import { useState } from 'react'
import { ConfirmDialog } from './ConfirmDialog'
import { useLocale } from '../i18n/LocaleProvider'
import { useAudienceStore } from '../stores/audienceStore'

/**
 * 해외 접속자의 성인 잠금 안내(2026-10-07). App 최상단에 한 번만 둔다.
 *
 * - self_declare: "18세 이상입니까?" 예/아니오. 예면 서버에 신고하고 보던 화면을 다시 불러온다.
 * - blocked: "이 지역에서는 볼 수 없어요" 알림.
 *
 * 국내(identity)는 여기로 오지 않는다 — 지금처럼 본인인증 화면으로 간다.
 */
export function AdultGatePrompt() {
  const { t } = useLocale()
  const prompt = useAudienceStore((state) => state.gatePrompt)
  const close = useAudienceStore((state) => state.closeGatePrompt)
  const declareAdult = useAudienceStore((state) => state.declareAdult)
  const refresh = useAudienceStore((state) => state.refresh)
  const [busy, setBusy] = useState(false)
  const [failed, setFailed] = useState(false)

  const dismiss = () => {
    setFailed(false)
    close()
  }

  const confirm = async () => {
    if (busy) return
    setBusy(true)
    setFailed(false)
    try {
      await declareAdult()
    } catch {
      // 지역이 바뀌었거나(국내·차단) 연결 실패 — 서버 판정으로 다시 맞추고 알린다.
      setFailed(true)
      void refresh(true)
    } finally {
      setBusy(false)
    }
  }

  if (prompt === 'blocked' || prompt === 'underage') {
    return (
      <ConfirmDialog
        open
        title={t(prompt === 'underage' ? 'adultGate.underage' : 'adultGate.blocked.lockTitle')}
        message={prompt === 'underage' ? undefined : t('adultGate.blocked.message')}
        actions={[{ label: t('adultGate.ok'), cancel: true, onClick: dismiss }]}
      />
    )
  }

  return (
    <ConfirmDialog
      open={prompt === 'self_declare'}
      title={t('adultGate.selfDeclare.title')}
      message={failed ? t('adultGate.failed') : t('adultGate.selfDeclare.message')}
      actions={[
        { label: busy ? '…' : t('adultGate.yes'), onClick: () => { void confirm() } },
        { label: t('adultGate.no'), cancel: true, onClick: dismiss },
      ]}
    />
  )
}
