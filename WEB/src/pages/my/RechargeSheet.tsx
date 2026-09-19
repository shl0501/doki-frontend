import { useEffect, useMemo, useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { ApiError } from '../../api/client'
import { paymentApi, type PaymentCompletion, type PaymentOrder } from '../../api/paymentApi'
import { Icon } from '../../components/Icon'
import { Sheet } from '../../components/Sheet'
import { TermsDocumentSheet } from '../../components/TermsDocumentSheet'
import { buildCreditPackages, type CreditPackage } from '../../config/sampleData'
import { formatNumber } from '../../domain/korean'
import type { TermsDocumentId } from '../../domain/termsDocuments'
import { pendingFlow } from '../../payments/pendingFlow'
import { requestCreditPayment } from '../../payments/portOneClient'
import { useAuthStore } from '../../stores/authStore'
import { useRemoteConfigStore } from '../../stores/remoteConfigStore'
import './RechargeSheet.css'

interface RechargeSheetProps {
  open: boolean
  balance: number
  onClose: () => void
  onPurchased: (payment: PaymentCompletion) => void
}

type CheckoutState = 'selecting' | 'confirming' | 'paying' | 'success'

function formatPhoneNumber(value: string): string {
  const digits = value.replace(/\D/g, '').slice(0, 11)
  if (digits.length <= 3) return digits
  if (digits.length <= 7) return `${digits.slice(0, 3)}-${digits.slice(3)}`
  return `${digits.slice(0, 3)}-${digits.slice(3, 7)}-${digits.slice(7)}`
}

export function RechargeSheet({ open, balance, onClose, onPurchased }: RechargeSheetProps) {
  const navigate = useNavigate()
  const memberEmail = useAuthStore((state) => state.member?.email ?? '')
  const configValues = useRemoteConfigStore((state) => state.values)
  const fallbackPackages = useMemo(() => buildCreditPackages(configValues), [configValues])
  const [serverPackages, setServerPackages] = useState<CreditPackage[] | null>(null)
  const creditPackages = serverPackages ?? fallbackPackages
  const [selected, setSelected] = useState<CreditPackage | null>(null)
  const [order, setOrder] = useState<PaymentOrder | null>(null)
  const [agreed, setAgreed] = useState(false)
  const [showConsentSheet, setShowConsentSheet] = useState(false)
  const [presentedDocument, setPresentedDocument] = useState<TermsDocumentId | null>(null)
  const [checkoutState, setCheckoutState] = useState<CheckoutState>('selecting')
  const [error, setError] = useState<string | null>(null)
  const [requiresIdentity, setRequiresIdentity] = useState(false)
  const [customerName, setCustomerName] = useState('')
  const [customerEmail, setCustomerEmail] = useState('')
  const [customerPhone, setCustomerPhone] = useState('')
  const [idempotencyKey, setIdempotencyKey] = useState<string | null>(null)

  useEffect(() => {
    if (!open) return
    const controller = new AbortController()
    void paymentApi.packages(controller.signal).then((packages) => {
      setServerPackages(packages.map((pack, index) => ({
        id: pack.id,
        productId: String(pack.id),
        credits: pack.credits,
        priceWon: pack.price ?? 0,
        price: `${(pack.price ?? 0).toLocaleString('ko-KR')}원`,
        badge: index === 1 ? '인기' : index === packages.length - 1 ? '베스트' : null,
      })))
    }).catch(() => {
      // 서버 가격표를 못 읽으면 유효한 app_config 폴백만 그대로 사용한다.
    })
    return () => controller.abort()
  }, [open])

  const close = () => {
    if (checkoutState === 'paying') return
    setSelected(null)
    setOrder(null)
    setAgreed(false)
    setShowConsentSheet(false)
    setPresentedDocument(null)
    setCheckoutState('selecting')
    setError(null)
    setRequiresIdentity(false)
    setCustomerName('')
    setCustomerEmail('')
    setCustomerPhone('')
    setIdempotencyKey(null)
    onClose()
  }

  const choose = (pack: CreditPackage) => {
    setSelected(pack)
    setOrder(null)
    setIdempotencyKey(crypto.randomUUID())
    setCustomerEmail((current) => current || memberEmail)
    setAgreed(false)
    setShowConsentSheet(false)
    setError(null)
    setRequiresIdentity(false)
    setCheckoutState('confirming')
    if (pack.priceWon <= 0 || pack.credits <= 0) {
      setError('상품 가격 정보를 불러오지 못했습니다. 잠시 후 다시 시도해 주세요.')
      return
    }
  }

  const pay = async () => {
    if (!selected || !agreed || checkoutState === 'paying') return
    const name = customerName.trim()
    const email = customerEmail.trim()
    const phoneNumber = customerPhone.replace(/[^0-9]/g, '')
    if (name.length < 2) {
      setError('결제자 이름을 두 글자 이상 입력해 주세요.')
      return
    }
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
      setError('결제 안내를 받을 이메일 주소를 확인해 주세요.')
      return
    }
    if (!/^0\d{9,10}$/.test(phoneNumber)) {
      setError('휴대폰 번호를 010-1234-5678 형식으로 입력해 주세요.')
      return
    }
    setCheckoutState('paying')
    setError(null)
    setRequiresIdentity(false)
    try {
      const packageId = Number.parseInt(selected.productId, 10)
      if (!Number.isFinite(packageId)) throw new Error('상품 번호가 올바르지 않습니다.')
      const key = idempotencyKey ?? crypto.randomUUID()
      if (!idempotencyKey) setIdempotencyKey(key)

      let activeOrder = order
      if (!activeOrder) {
        activeOrder = await paymentApi.createOrder(packageId, key)
        pendingFlow.savePayment(activeOrder)
        setOrder(activeOrder)
      }

      const result = await requestCreditPayment(activeOrder, {
        name,
        email,
        phone_number: phoneNumber,
      })
      if (result === 'redirected') return

      const completion = await paymentApi.complete(activeOrder.payment_id)
      if (completion.status !== 'paid') {
        setError(completion.message ?? '결제를 확인하고 있습니다. 결제 내역에서 다시 확인해 주세요.')
        setCheckoutState('confirming')
        return
      }
      pendingFlow.clearPayment(activeOrder.payment_id)
      onPurchased(completion)
      setCheckoutState('success')
    } catch (cause) {
      if (cause instanceof ApiError && cause.code === 'IDENTITY_VERIFICATION_REQUIRED') {
        setRequiresIdentity(true)
      }
      setError(cause instanceof Error ? cause.message : '결제를 시작하지 못했습니다.')
      setCheckoutState('confirming')
    }
  }

  return (
    <Sheet
      open={open}
      onClose={close}
      title={checkoutState === 'selecting' ? '크레딧 충전' : checkoutState === 'success' ? '충전 완료' : '결제 확인'}
      detent={checkoutState === 'selecting' ? 'medium' : 'large'}
    >
      <div className="recharge">
        {checkoutState === 'selecting' ? (
          <>
            <p className="recharge__balance">보유 {formatNumber(balance)} 크레딧</p>
            <div className="recharge__grid">
              {creditPackages.map((pack) => (
                <button
                  key={pack.id}
                  type="button"
                  className="recharge__card"
                  disabled={pack.priceWon <= 0 || pack.credits <= 0}
                  onClick={() => choose(pack)}
                >
                  <strong>{formatNumber(pack.credits)}</strong>
                  <span className="recharge__unit">크레딧</span>
                  <span className="recharge__price">{pack.priceWon > 0 ? pack.price : '가격 준비 중'}</span>
                  {pack.badge && <span className="recharge__badge">{pack.badge}</span>}
                </button>
              ))}
            </div>
          </>
        ) : checkoutState === 'success' && selected ? (
          <div className="recharge__success">
            <span>✓</span>
            <h3>{formatNumber(selected.credits)} 크레딧 충전 완료</h3>
            <p>새 잔액은 서버 확인 후 MY 화면에 반영됩니다.</p>
            <button type="button" className="recharge__primary" onClick={close}>확인</button>
          </div>
        ) : selected ? (
          <div className="recharge__checkout">
            <button type="button" className="recharge__back" disabled={checkoutState === 'paying'} onClick={() => setCheckoutState('selecting')}>
              다른 상품 선택
            </button>

            <div className="recharge__order">
              <div><span>상품</span><strong>{formatNumber(selected.credits)} 크레딧</strong></div>
              <div>
                <span>결제 금액</span>
                <strong>
                  {order
                    ? `${order.total_amount.toLocaleString('ko-KR')}원`
                    : `${selected.priceWon.toLocaleString('ko-KR')}원`}
                </strong>
              </div>
            </div>

            <fieldset className="recharge__customer" disabled={checkoutState === 'paying'}>
              <legend>결제자 정보</legend>
              <label>
                <span>이름</span>
                <input
                  type="text"
                  autoComplete="name"
                  maxLength={50}
                  value={customerName}
                  onChange={(event) => setCustomerName(event.target.value)}
                  placeholder="실명을 입력해 주세요"
                />
              </label>
              <label>
                <span>이메일</span>
                <input
                  type="email"
                  inputMode="email"
                  autoComplete="email"
                  value={customerEmail}
                  onChange={(event) => setCustomerEmail(event.target.value)}
                  placeholder="name@example.com"
                />
              </label>
              <label>
                <span>휴대폰 번호</span>
                <input
                  type="tel"
                  inputMode="tel"
                  autoComplete="tel"
                  maxLength={15}
                  value={customerPhone}
                  onChange={(event) => setCustomerPhone(formatPhoneNumber(event.target.value))}
                  placeholder="숫자만 입력"
                />
              </label>
              <p>KG이니시스 결제창을 여는 데 사용하며 도키랩스에는 별도로 저장하지 않습니다.</p>
            </fieldset>

            <div className="recharge__policy">
              <h3>구매 전 확인해 주세요</h3>
              <details open>
                <summary>상품·제공 안내</summary>
                <p>크레딧은 도키랩스의 디지털 콘텐츠와 캐릭터 대화 이용에 사용됩니다. 결제 승인 후 계정에 즉시 충전됩니다.</p>
              </details>
              <details>
                <summary>결제 안내</summary>
                <p>결제 금액은 서버가 정한 상품 가격으로 확정됩니다. 카드 정보는 포트원·KG이니시스 보안창에서 처리하며 도키랩스에 저장하지 않습니다.</p>
              </details>
              <details>
                <summary>취소·환불 안내</summary>
                <p>사용하지 않은 크레딧은 결제 내역에서 전액 환불을 신청할 수 있습니다. 일부 사용한 경우 사용분을 제외한 잔액 기준으로 환불되며, 이미 제공·사용된 디지털 콘텐츠는 청약철회가 제한될 수 있습니다. 결제 오류나 서비스 장애는 고객문의로 접수해 주세요.</p>
              </details>
              <details>
                <summary>문의·영수증</summary>
                <p>결제 결과와 영수증은 결제 내역에서 확인할 수 있습니다. 환불·이용 문의는 설정의 고객문의로 접수해 주세요.</p>
              </details>
            </div>

            <button
              type="button"
              className="recharge__consent-entry"
              disabled={checkoutState === 'paying'}
              onClick={() => setShowConsentSheet(true)}
            >
              <label className="recharge__agree" onClick={(event) => event.stopPropagation()}>
                <input type="checkbox" checked={agreed} onChange={(event) => setAgreed(event.target.checked)} />
                <span><b>[필수]</b> 결제 서비스 이용 약관, 개인정보 처리 동의</span>
              </label>
              <Icon name="chevron_right" size={14} bold color="var(--secondary-text)" />
            </button>

            {error && <p className="recharge__error" role="alert">{error}</p>}
            {requiresIdentity && (
              <button
                type="button"
                className="recharge__verify"
                onClick={() => { close(); navigate('/identity-verification?returnTo=/my') }}
              >
                본인인증 하러 가기
              </button>
            )}

            <button type="button" className="recharge__primary" disabled={!agreed || checkoutState === 'paying'} onClick={() => void pay()}>
              {checkoutState === 'paying'
                ? '결제 확인 중…'
                : `${(order?.total_amount ?? selected.priceWon).toLocaleString('ko-KR')}원 결제하기`}
            </button>
            <p className="recharge__secure">결제 정보는 도키랩스에 저장되지 않으며 포트원·KG이니시스 보안창에서 처리됩니다.</p>
          </div>
        ) : null}
      </div>
      <Sheet open={showConsentSheet} onClose={() => setShowConsentSheet(false)} detent="large">
        <div className="recharge__consent-sheet">
          <h2>약관 동의</h2>
          {([
            ['서비스 이용약관', 'termsOfService'],
            ['개인(신용)정보 수집 및 이용 동의', 'privacyConsent'],
            ['개인(신용)정보 제3자 제공 동의', 'privacyPolicy'],
          ] as const).map(([label, document]) => (
            <button key={label} type="button" className="recharge__consent-doc" onClick={() => setPresentedDocument(document)}>
              <span>{label}</span>
              <Icon name="chevron_right" size={14} bold color="var(--secondary-text)" />
            </button>
          ))}
        </div>
      </Sheet>
      <TermsDocumentSheet document={presentedDocument} onClose={() => setPresentedDocument(null)} />
    </Sheet>
  )
}
