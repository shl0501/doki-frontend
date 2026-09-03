import { useState } from 'react'
import { Icon } from '../components/Icon'
import { TermsDocumentSheet } from '../components/TermsDocumentSheet'
import { CONSENT_ITEMS, type TermsDocumentId } from '../domain/termsDocuments'
import { useAuthStore } from '../stores/authStore'
import { useConsentStore } from '../stores/consentStore'
import { useTermsStore } from '../stores/termsStore'
import { ConfirmDialog } from '../components/ConfirmDialog'
import './TermsConsentPage.css'

/**
 * 신규 가입(또는 동의 기록이 없는 계정) 직후, 앱 진입 전에 뜨는 약관 동의 화면.
 * iOS `TermsConsentView` 대응 — AuthGate 가 라우트 대신 제자리에 렌더해
 * 딥링크를 포함한 모든 경로를 막는다.
 */
export default function TermsConsentPage() {
  const member = useAuthStore((state) => state.member)
  const completeConsent = useConsentStore((state) => state.completeConsent)
  const requiredDocumentsReady = useTermsStore((state) => state.requiredDocumentsReady)

  const [checkedIds, setCheckedIds] = useState<Set<string>>(new Set())
  const [presentedDocument, setPresentedDocument] = useState<TermsDocumentId | null>(null)
  const [isSubmitting, setIsSubmitting] = useState(false)
  const [saveFailed, setSaveFailed] = useState(false)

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
          서비스 이용을 위해
          <br />
          약관에 동의해 주세요
        </h1>
        <p>
          {requiredDocumentsReady
            ? '필수 항목에 동의해야 서비스를 시작할 수 있어요'
            : '최신 약관을 불러오는 중이에요. 네트워크를 확인해 주세요'}
        </p>
        <p>AI 캐릭터의 대화·음성·이미지·영상은 생성형 AI로 만들어질 수 있어요</p>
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

      <button
        type="button"
        className="consent__continue"
        disabled={!canContinue || isSubmitting}
        onClick={() => void submit()}
      >
        {isSubmitting ? '저장 중…' : '동의하고 시작하기'}
      </button>

      <TermsDocumentSheet document={presentedDocument} onClose={() => setPresentedDocument(null)} />
      <ConfirmDialog
        open={saveFailed}
        title="동의를 저장하지 못했어요"
        message="네트워크 연결을 확인하고 다시 시도해 주세요."
        actions={[{ label: '확인', cancel: true, onClick: () => setSaveFailed(false) }]}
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
