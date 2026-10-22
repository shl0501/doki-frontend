import { useCallback, useEffect, useRef, useState } from 'react'
import { Icon } from '../components/Icon'
import { TermsDocumentSheet } from '../components/TermsDocumentSheet'
import { CONSENT_ITEMS, type TermsDocumentId } from '../domain/termsDocuments'
import { TERMS_RETRY_ATTEMPTS, termsRetryDelayMs } from '../domain/retryBackoff'
import { useAuthStore } from '../stores/authStore'
import { useConsentStore } from '../stores/consentStore'
import { useTermsStore } from '../stores/termsStore'
import { ConfirmDialog } from '../components/ConfirmDialog'
import { useLocale } from '../i18n/LocaleProvider'
import './TermsConsentPage.css'

/**
 * 신규 가입(또는 동의 기록이 없는 계정) 직후, 앱 진입 전에 뜨는 약관 동의 화면.
 * iOS `TermsConsentView` 대응 — AuthGate 가 라우트 대신 제자리에 렌더해
 * 딥링크를 포함한 모든 경로를 막는다.
 *
 * 약관은 이 화면이 스스로 받는다(iOS 035e54b). 앱 시작 때의 조회가 서버보다 빨라 한 번 실패하면
 * 다시 시도할 곳이 없어 동의 버튼이 회색에서 돌아오지 않았다 — 콜드 스타트와 첫 실행이 겹치면
 * 심사원도 같은 화면을 본다. 1·2·4초 간격으로 세 번 두드리고, 그래도 없으면 사람이 누를 수 있는
 * '다시 시도'를 띄운다. 본문 없이 동의를 받지는 않는다 — 번들 본문은 오류 안내문이라 그걸로
 * 동의시키는 셈이 된다.
 */
export default function TermsConsentPage() {
  const { locale, t } = useLocale()
  const member = useAuthStore((state) => state.member)
  const completeConsent = useConsentStore((state) => state.completeConsent)
  const requiredDocumentsReady = useTermsStore((state) => (
    state.locale === locale && state.requiredDocumentsReady
  ))
  const refreshTerms = useTermsStore((state) => state.refresh)

  const [checkedIds, setCheckedIds] = useState<Set<string>>(new Set())
  const [presentedDocument, setPresentedDocument] = useState<TermsDocumentId | null>(null)
  const [isSubmitting, setIsSubmitting] = useState(false)
  const [saveFailed, setSaveFailed] = useState(false)
  const [loadFailed, setLoadFailed] = useState(false)
  const [isRetrying, setIsRetrying] = useState(false)
  const mounted = useRef(true)

  useEffect(() => {
    mounted.current = true
    return () => {
      mounted.current = false
    }
  }, [])

  /** 세 번 두드린다. 화면이 떠난 뒤(alive=false)엔 조용히 접는다. */
  const loadTerms = useCallback(
    async (alive: () => boolean): Promise<boolean> => {
      const cached = useTermsStore.getState()
      if (cached.locale === locale && cached.requiredDocumentsReady) return true
      for (let attempt = 0; attempt < TERMS_RETRY_ATTEMPTS; attempt += 1) {
        if (await refreshTerms(locale)) return true
        if (!alive()) return false
        if (attempt < TERMS_RETRY_ATTEMPTS - 1) {
          await new Promise((resolve) => window.setTimeout(resolve, termsRetryDelayMs(attempt)))
          if (!alive()) return false
        }
      }
      return false
    },
    [locale, refreshTerms],
  )

  useEffect(() => {
    let alive = true
    void loadTerms(() => alive).then((ok) => {
      if (alive && !ok) setLoadFailed(true)
    })
    return () => {
      alive = false
    }
  }, [loadTerms])

  const retry = async () => {
    setIsRetrying(true)
    const ok = await loadTerms(() => mounted.current)
    if (!mounted.current) return
    setIsRetrying(false)
    setLoadFailed(!ok)
  }

  const requiredIds = CONSENT_ITEMS.filter((item) => item.isRequired).map((item) => item.id)
  const allChecked = checkedIds.size === CONSENT_ITEMS.length
  const canContinue = requiredDocumentsReady && requiredIds.every((id) => checkedIds.has(id))

  const toggle = (id: string) => {
    setCheckedIds((prev) => {
      const next = new Set(prev)
      if (next.has(id)) next.delete(id)
      else next.add(id)
      return next
    })
  }

  const toggleAll = () => {
    setCheckedIds(allChecked ? new Set() : new Set(CONSENT_ITEMS.map((item) => item.id)))
  }

  const submit = async () => {
    if (!canContinue || !member) return
    setIsSubmitting(true)
    const saved = await completeConsent(member.id, checkedIds.has('marketing'))
    setIsSubmitting(false)
    if (!saved) setSaveFailed(true)
  }

  return (
    <div className="consent">
      <div className="consent__title">
        <h1>
          {t('terms.consentEyebrow')}
          <br />
          {t('terms.consentTitle')}
        </h1>
        <p>
          {requiredDocumentsReady ? (
            t('terms.consentSubtitle')
          ) : loadFailed ? (
            <>
              {t('terms.loadFailed')}
              <button
                type="button"
                className="consent__retry"
                disabled={isRetrying}
                onClick={() => void retry()}
              >
                {t(isRetrying ? 'common.loading' : 'common.retry')}
              </button>
            </>
          ) : (
            t('terms.loading')
          )}
        </p>
        <p>{t('terms.aiNotice')}</p>
      </div>

      <button type="button" className="consent__all" onClick={toggleAll}>
        <Checkmark isOn={allChecked} />
        <strong>{t('terms.agreeAll')}</strong>
      </button>

      <div className="consent__items">
        {CONSENT_ITEMS.map((item) => (
          <div key={item.id} className="consent__item">
            <button type="button" className="consent__item-toggle" onClick={() => toggle(item.id)}>
              <Checkmark isOn={checkedIds.has(item.id)} />
              <span className="consent__item-title">{t(item.title)}</span>
              <span className={`consent__item-tag${item.isRequired ? ' is-required' : ''}`}>
                {t(item.isRequired ? 'terms.requiredParen' : 'terms.optionalParen')}
              </span>
            </button>
            {item.document && (
              <button
                type="button"
                className="consent__view"
                onClick={() => setPresentedDocument(item.document)}
              >
                {t('common.view')}
              </button>
            )}
          </div>
        ))}
      </div>

      <div className="spacer" />

      <button
        type="button"
        className="consent__continue"
        disabled={!canContinue || isSubmitting}
        onClick={() => void submit()}
      >
        {t(isSubmitting ? 'terms.saving' : 'terms.agreeAndStart')}
      </button>

      <TermsDocumentSheet document={presentedDocument} onClose={() => setPresentedDocument(null)} />
      <ConfirmDialog
        open={saveFailed}
        title={t('terms.saveFailed')}
        message={t('terms.saveFailedHint')}
        actions={[{ label: t('common.confirm'), cancel: true, onClick: () => setSaveFailed(false) }]}
      />
    </div>
  )
}

function Checkmark({ isOn }: { isOn: boolean }) {
  return (
    <span className={`consent__check${isOn ? ' is-on' : ''}`}>
      <Icon name="check" size={12} bold />
    </span>
  )
}
