import { useState } from 'react'
import { Icon } from '../components/Icon'
import { TermsDocumentSheet } from '../components/TermsDocumentSheet'
import { CONSENT_ITEMS, type TermsDocumentId } from '../domain/termsDocuments'
import { useAuthStore } from '../stores/authStore'
import { useConsentStore } from '../stores/consentStore'
import './TermsConsentPage.css'

/**
 * 신규 가입(또는 동의 기록이 없는 계정) 직후, 앱 진입 전에 뜨는 약관 동의 화면.
 * iOS `TermsConsentView` 대응 — AuthGate 가 라우트 대신 제자리에 렌더해
 * 딥링크를 포함한 모든 경로를 막는다.
 */
export default function TermsConsentPage() {
  const member = useAuthStore((state) => state.member)
  const completeConsent = useConsentStore((state) => state.completeConsent)

  const [checkedIds, setCheckedIds] = useState<Set<string>>(new Set())
  const [presentedDocument, setPresentedDocument] = useState<TermsDocumentId | null>(null)

  const requiredIds = CONSENT_ITEMS.filter((item) => item.isRequired).map((item) => item.id)
  const allChecked = checkedIds.size === CONSENT_ITEMS.length
  const canContinue = requiredIds.every((id) => checkedIds.has(id))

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

  const submit = () => {
    if (!canContinue || !member) return
    completeConsent(member.id, checkedIds.has('marketing'))
  }

  return (
    <div className="consent">
      <div className="consent__title">
        <h1>
          서비스 이용을 위해
          <br />
          약관에 동의해 주세요
        </h1>
        <p>필수 항목에 동의해야 서비스를 시작할 수 있어요</p>
      </div>

      <button type="button" className="consent__all" onClick={toggleAll}>
        <Checkmark isOn={allChecked} />
        <strong>전체 동의</strong>
      </button>

      <div className="consent__items">
        {CONSENT_ITEMS.map((item) => (
          <div key={item.id} className="consent__item">
            <button type="button" className="consent__item-toggle" onClick={() => toggle(item.id)}>
              <Checkmark isOn={checkedIds.has(item.id)} />
              <span className="consent__item-title">{item.title}</span>
              <span className={`consent__item-tag${item.isRequired ? ' is-required' : ''}`}>
                {item.isRequired ? '(필수)' : '(선택)'}
              </span>
            </button>
            {item.document && (
              <button
                type="button"
                className="consent__view"
                onClick={() => setPresentedDocument(item.document)}
              >
                보기
              </button>
            )}
          </div>
        ))}
      </div>

      <div className="spacer" />

      <button type="button" className="consent__continue" disabled={!canContinue} onClick={submit}>
        동의하고 시작하기
      </button>

      <TermsDocumentSheet document={presentedDocument} onClose={() => setPresentedDocument(null)} />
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
