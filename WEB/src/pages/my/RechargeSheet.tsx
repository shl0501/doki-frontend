import { useEffect, useMemo, useRef, useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { ApiError, isAbortError } from '../../api/client'
import { consentApi } from '../../api/consentApi'
import {
  paymentApi,
  resolveOrderPaymentMethod,
  type CreditPackageOffer,
  type PaymentCompletion,
  type PaymentMethod,
  type PaymentOrder,
} from '../../api/paymentApi'
import { preregisterApi } from '../../api/preregisterApi'
import { Sheet } from '../../components/Sheet'
import { TermsDocumentSheet } from '../../components/TermsDocumentSheet'
import { buildCreditPackages, type CreditPackage } from '../../config/sampleData'
import { PORTONE_PAYMENT_CHANNEL_TYPE } from '../../config/env'
import { formatNumber } from '../../domain/korean'
import { formatCurrency } from '../../domain/money'
import type { TermsDocumentId } from '../../domain/termsDocuments'
import { useLocale } from '../../i18n/LocaleProvider'
import { pendingFlow } from '../../payments/pendingFlow'
import {
  isPortOneCancel,
  loadPayPalButtons,
  PORTONE_UI_CONTAINER_CLASS,
  requestCreditPayment,
} from '../../payments/portOneClient'
import { useAuthStore } from '../../stores/authStore'
import { useCreditPolicyCopy, useRemoteConfigStore } from '../../stores/remoteConfigStore'
import './RechargeSheet.css'

interface RechargeSheetProps {
  open: boolean
  balance: number
  onClose: () => void
  onPurchased: (payment: PaymentCompletion) => void
  /**
   * 앱 사전신청 특가 창에서 고른 상품. 값이 있으면 상시 가격표 대신 특가 상품을 싣고
   * 그 상품의 결제 확인 화면으로 바로 연다.
   */
  offerPackageId?: number | null
  /** 특가가 닫혔거나 고른 상품이 사라졌을 때. 부른 쪽이 선택을 지운다. */
  onOfferUnavailable?: () => void
}

type CheckoutState = 'selecting' | 'confirming' | 'paying' | 'success'

const PAYMENT_CONSENTS = [
  ['결제 서비스 이용약관', 'paymentTerms'],
  ['개인정보 수집 및 이용 동의', 'paymentPrivacyConsent'],
  ['개인정보 제3자 제공 동의', 'paymentThirdParty'],
] as const satisfies readonly (readonly [string, TermsDocumentId])[]

function formatPhoneNumber(value: string): string {
  const digits = value.replace(/\D/g, '').slice(0, 11)
  if (digits.length <= 3) return digits
  if (digits.length <= 7) return `${digits.slice(0, 3)}-${digits.slice(3)}`
  return `${digits.slice(0, 3)}-${digits.slice(3, 7)}-${digits.slice(7)}`
}

export function RechargeSheet({
  open,
  balance,
  onClose,
  onPurchased,
  offerPackageId = null,
  onOfferUnavailable,
}: RechargeSheetProps) {
  const { locale, t } = useLocale()
  // 유효기간·환불 기간은 원격 설정(credit.paid_expire_months / payment.self_cancel_days)으로 만든다.
  const policy = useCreditPolicyCopy(locale)
  const navigate = useNavigate()
  const memberEmail = useAuthStore((state) => state.member?.email ?? '')
  const configValues = useRemoteConfigStore((state) => state.values)
  const fallbackPackages = useMemo(() => buildCreditPackages(configValues), [configValues])
  const [serverPackages, setServerPackages] = useState<CreditPackage[] | null>(null)
  const creditPackages = serverPackages ?? fallbackPackages
  const [selected, setSelected] = useState<CreditPackage | null>(null)
  const [order, setOrder] = useState<PaymentOrder | null>(null)
  const [agreedDocuments, setAgreedDocuments] = useState<Set<TermsDocumentId>>(() => new Set())
  const agreed = PAYMENT_CONSENTS.every(([, document]) => agreedDocuments.has(document))
  const [presentedDocument, setPresentedDocument] = useState<TermsDocumentId | null>(null)
  const [checkoutState, setCheckoutState] = useState<CheckoutState>('selecting')
  const [error, setError] = useState<string | null>(null)
  const [requiresIdentity, setRequiresIdentity] = useState(false)
  const [customerName, setCustomerName] = useState('')
  const [customerEmail, setCustomerEmail] = useState('')
  const [customerPhone, setCustomerPhone] = useState('')
  const [idempotencyKey, setIdempotencyKey] = useState<string | null>(null)
  /** 오류는 아니지만 알려야 하는 말(특가가 닫혔다 등). */
  const [notice, setNotice] = useState<string | null>(null)
  /** 서버가 접속 국가로 정한 결제수단. 새 필드가 없는 옛 서버면 card. */
  const [catalogMethod, setCatalogMethod] = useState<PaymentMethod>('card')
  const [catalogCountry, setCatalogCountry] = useState<string | null>(null)
  const [devPayPalKr, setDevPayPalKr] = useState(false)
  const [paymentAvailable, setPaymentAvailable] = useState(true)
  /** PayPal 버튼을 그려 달라고 요청한 주문(paymentId). 같은 주문을 두 번 그리지 않는다. */
  const [paypalOrderId, setPaypalOrderId] = useState<string | null>(null)
  const paypalLoadedFor = useRef<string | null>(null)
  const paymentMethod = resolveOrderPaymentMethod(order, catalogMethod)
  const isPayPal = paymentMethod === 'paypal'
  // 전환 중 옛 config.json 에는 채널 타입이 없으므로 기존 개발 사이트 안내를 유지한다.
  const isTestCardCheckout = !isPayPal && (PORTONE_PAYMENT_CHANNEL_TYPE === 'TEST'
    || (!PORTONE_PAYMENT_CHANNEL_TYPE && window.location.hostname === 'dev.dokilabs.com'))

  useEffect(() => {
    if (!open) return
    const controller = new AbortController()
    const toPackages = (packages: CreditPackageOffer[]): CreditPackage[] =>
      packages.map((pack, index) => ({
        id: pack.id,
        productId: String(pack.id),
        credits: pack.credits,
        priceWon: pack.price ?? 0,
        price: formatCurrency(pack.price ?? 0, pack.currency, locale),
        currency: pack.currency,
        badge: packages.length < 2 ? null : index === 1 ? '인기' : index === packages.length - 1 ? '베스트' : null,
      }))
    const applyCatalogPolicy = (catalog: { paymentMethod: PaymentMethod; paymentAvailable: boolean; country: string | null }) => {
      setCatalogMethod(catalog.paymentMethod)
      // 서버가 아직 시험 모드를 지원하지 않으면 카드 주문으로 잘못 진행하지 않는다.
      setPaymentAvailable(catalog.paymentAvailable && (!devPayPalKr || catalog.paymentMethod === 'paypal'))
      setCatalogCountry(catalog.country)
    }
    const loadRegular = () =>
      paymentApi.catalog(controller.signal, devPayPalKr).then((catalog) => {
        applyCatalogPolicy(catalog)
        setServerPackages(toPackages(catalog.packages))
        if (devPayPalKr && catalog.paymentMethod !== 'paypal') {
          setNotice('PayPal 시험 결제가 서버에서 열리지 않았어요.')
        }
      }).catch(() => {
        // 서버 가격표를 못 읽으면 유효한 app_config 폴백만 그대로 사용한다.
      })

    if (offerPackageId === null) {
      void loadRegular()
      return () => controller.abort()
    }

    // 특가 경로도 결제수단·결제 가능 여부는 상시 가격표 응답에서 받는다.
    void paymentApi.catalog(controller.signal, devPayPalKr).then(applyCatalogPolicy).catch(() => undefined)

    void preregisterApi.offers(controller.signal).then((offers) => {
      const packages = toPackages(offers).map((pack) => ({ ...pack, badge: null }))
      const claimed = packages.find((pack) => pack.id === offerPackageId)
      if (!claimed) {
        // 특가가 닫혔거나 상품이 내려갔다. 상시 가격표로 돌아가고 선택은 지운다.
        setNotice(t('고르신 특가 상품은 지금 구매할 수 없어요. 상시 상품으로 안내해 드릴게요.'))
        onOfferUnavailable?.()
        return loadRegular()
      }
      setServerPackages(packages)
      setSelected(claimed)
      setOrder(null)
      setIdempotencyKey(crypto.randomUUID())
      setCustomerEmail((current) => current || memberEmail)
      setCheckoutState('confirming')
      return undefined
    }).catch((cause) => {
      if (isAbortError(cause)) return undefined
      setNotice(t('특가 상품을 불러오지 못했어요. 상시 상품으로 안내해 드릴게요.'))
      return loadRegular()
    })
    return () => controller.abort()
    // 열릴 때 한 번 싣는다. 부모가 넘기는 콜백이 바뀌었다고 다시 싣지 않는다.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [open, locale, offerPackageId, devPayPalKr])

  const close = () => {
    if (checkoutState === 'paying') return
    setSelected(null)
    setOrder(null)
    setAgreedDocuments(new Set())
    setPresentedDocument(null)
    setCheckoutState('selecting')
    setError(null)
    setRequiresIdentity(false)
    setCustomerName('')
    setCustomerEmail('')
    setCustomerPhone('')
    setIdempotencyKey(null)
    setNotice(null)
    setServerPackages(null)
    setCatalogMethod('card')
    setCatalogCountry(null)
    setDevPayPalKr(false)
    setPaymentAvailable(true)
    resetPayPal()
    onClose()
  }

  const resetPayPal = () => {
    setPaypalOrderId(null)
    paypalLoadedFor.current = null
  }

  const choose = (pack: CreditPackage) => {
    setSelected(pack)
    setOrder(null)
    resetPayPal()
    setIdempotencyKey(crypto.randomUUID())
    setCustomerEmail((current) => current || memberEmail)
    setAgreedDocuments(new Set())
    setError(null)
    setRequiresIdentity(false)
    setCheckoutState('confirming')
    if (pack.priceWon <= 0 || pack.credits <= 0) {
      setError(t('상품 가격 정보를 불러오지 못했습니다. 잠시 후 다시 시도해 주세요.'))
      return
    }
  }

  const pay = async () => {
    if (!selected || !agreed || checkoutState === 'paying' || !paymentAvailable) return
    const name = customerName.trim()
    const email = customerEmail.trim()
    const phoneNumber = customerPhone.replace(/[^0-9]/g, '')
    if (name.length < 2) {
      setError(t('결제자 이름을 두 글자 이상 입력해 주세요.'))
      return
    }
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
      setError(t('결제 안내를 받을 이메일 주소를 확인해 주세요.'))
      return
    }
    // 휴대폰 번호는 국내 카드 결제창(KG이니시스)에만 필요하다. PayPal 은 PayPal 계정 정보를 쓴다.
    if (!isPayPal && !/^0\d{9,10}$/.test(phoneNumber)) {
      setError(t('휴대폰 번호를 010-1234-5678 형식으로 입력해 주세요.'))
      return
    }
    setCheckoutState('paying')
    setError(null)
    setRequiresIdentity(false)
    try {
      const packageId = Number.parseInt(selected.productId, 10)
      if (!Number.isFinite(packageId)) throw new Error(t('상품 번호가 올바르지 않습니다.'))
      const key = idempotencyKey ?? crypto.randomUUID()
      if (!idempotencyKey) setIdempotencyKey(key)

      let activeOrder = order
      if (!activeOrder) {
        await consentApi.recordAction('payment', key)
        activeOrder = await paymentApi.createOrder(packageId, key, undefined, devPayPalKr)
        pendingFlow.savePayment(activeOrder)
        setOrder(activeOrder)
      }

      if (resolveOrderPaymentMethod(activeOrder, catalogMethod) === 'paypal') {
        // PayPal 은 결제창을 바로 여는 대신 버튼을 그린다. 구매자가 버튼을 누르면 콜백으로 이어진다.
        setPaypalOrderId(activeOrder.payment_id)
        setCheckoutState('confirming')
        return
      }

      const result = await requestCreditPayment(activeOrder, {
        name,
        email,
        phone_number: phoneNumber,
      })
      if (result === 'redirected') return

      await completeOrder(activeOrder.payment_id)
    } catch (cause) {
      if (cause instanceof ApiError && cause.code === 'IDENTITY_VERIFICATION_REQUIRED') {
        setRequiresIdentity(true)
      }
      if (cause instanceof ApiError && cause.code === 'OFFER_NOT_AVAILABLE') {
        onOfferUnavailable?.()
      }
      setError(cause instanceof Error ? cause.message : t('결제를 시작하지 못했습니다.'))
      setCheckoutState('confirming')
    }
  }

  async function completeOrder(paymentId: string) {
    const completion = await paymentApi.complete(paymentId)
    if (completion.status !== 'paid') {
      setError(completion.message ?? t('결제를 확인하고 있습니다. 결제 내역에서 다시 확인해 주세요.'))
      setCheckoutState('confirming')
      return
    }
    pendingFlow.clearPayment(paymentId)
    onPurchased(completion)
    setCheckoutState('success')
  }

  // 해외 결제: 주문이 준비되면 컨테이너에 PayPal 버튼을 그린다.
  useEffect(() => {
    if (!paypalOrderId || !order || order.payment_id !== paypalOrderId) return
    if (paypalLoadedFor.current === paypalOrderId) return
    paypalLoadedFor.current = paypalOrderId
    const customer = { name: customerName.trim(), email: customerEmail.trim() }
    loadPayPalButtons(order, customer, {
      onSuccess: (paymentId) => {
        setCheckoutState('paying')
        setError(null)
        completeOrder(paymentId).catch((cause) => {
          setError(cause instanceof Error ? cause.message : t('결제를 확인하고 있습니다. 결제 내역에서 다시 확인해 주세요.'))
          setCheckoutState('confirming')
        })
      },
      onFail: (failure) => {
        setError(isPortOneCancel(failure)
          ? t('PayPal 결제를 취소했어요. 다시 하려면 아래 PayPal 버튼을 눌러 주세요.')
          : t('PayPal 결제를 완료하지 못했어요. 잠시 후 다시 시도해 주세요.'))
        setCheckoutState('confirming')
      },
    }).catch(() => {
      paypalLoadedFor.current = null
      setPaypalOrderId(null)
      setError(t('PayPal 버튼을 불러오지 못했어요. 잠시 후 다시 시도해 주세요.'))
    })
    // 주문이 바뀔 때만 다시 그린다. 입력값 변화로 버튼을 다시 그리지 않는다.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [paypalOrderId, order])

  const paypalShown = isPayPal && paypalOrderId !== null && order?.payment_id === paypalOrderId

  return (
    <Sheet
      open={open}
      onClose={close}
      title={t(checkoutState === 'selecting' ? '크레딧 충전' : checkoutState === 'success' ? '충전 완료' : '결제 확인')}
      detent={checkoutState === 'selecting' ? 'medium' : 'large'}
    >
      <div className="recharge">
        {isTestCardCheckout && (
          <p className="recharge__test-notice" role="status">
            {t('테스트 결제 환경입니다. 카드에서 실제 결제됐다가 KG이니시스 정책에 따라 자동 취소됩니다. 실결제는 dokilabs.com에서 진행해 주세요.')}
          </p>
        )}
        {checkoutState === 'selecting' ? (
          <>
            <p className="recharge__balance">{t('보유')} {formatNumber(balance)} {t('크레딧')}</p>
            {window.location.hostname === 'dev.dokilabs.com' && catalogCountry === 'KR' && offerPackageId === null && (
              <button
                type="button"
                className="recharge__paypal-test-toggle"
                onClick={() => {
                  setPaymentAvailable(false)
                  setServerPackages(null)
                  setNotice(null)
                  setDevPayPalKr((current) => !current)
                }}
              >
                {devPayPalKr ? '국내 카드 결제로 돌아가기' : 'PayPal 실결제 시험 (USD)'}
              </button>
            )}
            {devPayPalKr && (
              <p className="recharge__test-notice" role="status">
                PayPal 실결제 주문입니다. 한국 PayPal 계정끼리는 결제가 제한될 수 있습니다. 결제 전 USD 금액을 확인해 주세요.
              </p>
            )}
            {notice && <p className="recharge__notice">{notice}</p>}
            {!paymentAvailable && (
              <p className="recharge__unavailable" role="status">{t('현재 지역에서는 결제할 수 없어요')}</p>
            )}
            <div className="recharge__grid">
              {creditPackages.map((pack) => (
                <button
                  key={pack.id}
                  type="button"
                  className="recharge__card"
                  disabled={!paymentAvailable || pack.priceWon <= 0 || pack.credits <= 0}
                  onClick={() => choose(pack)}
                >
                  <strong>{formatNumber(pack.credits)}</strong>
                  <span className="recharge__unit">{t('크레딧')}</span>
                  <span className="recharge__price">{pack.priceWon > 0 ? formatCurrency(pack.priceWon, pack.currency, locale) : t('가격 준비 중')}</span>
                  {pack.badge && <span className="recharge__badge">{t(pack.badge)}</span>}
                </button>
              ))}
            </div>
            <p className="recharge__expiry">{policy.expiry}</p>
          </>
        ) : checkoutState === 'success' && selected ? (
          <div className="recharge__success">
            <span>✓</span>
            <h3>{formatNumber(selected.credits)} {t('크레딧 충전 완료')}</h3>
            <p>{t('새 잔액은 서버 확인 후 MY 화면에 반영됩니다.')}</p>
            <button type="button" className="recharge__primary" onClick={close}>{t('확인')}</button>
          </div>
        ) : selected ? (
          <div className="recharge__checkout">
            <button type="button" className="recharge__back" disabled={checkoutState === 'paying'} onClick={() => { resetPayPal(); setCheckoutState('selecting') }}>
              {t('다른 상품 선택')}
            </button>

            <div className="recharge__order">
              <div><span>{t('상품')}</span><strong>{formatNumber(selected.credits)} {t('크레딧')}</strong></div>
              <div>
                <span>{t('결제 금액')}</span>
                <strong>
                  {order
                    ? formatCurrency(order.total_amount, order.currency, locale)
                    : formatCurrency(selected.priceWon, selected.currency, locale)}
                </strong>
              </div>
              <div><span>{t('이용기간')}</span><strong>{policy.validity}</strong></div>
            </div>
            <p className="recharge__refund">
              {policy.expiry}
              {' '}
              {policy.refund}
              {' '}
              <button type="button" onClick={() => setPresentedDocument('paymentTerms')}>{t('환불 규정 보기')}</button>
            </p>

            <fieldset className="recharge__customer" disabled={checkoutState === 'paying'}>
              <legend>{t('결제자 정보')}</legend>
              <label>
                <span>{t('이름')}</span>
                <input
                  type="text"
                  autoComplete="name"
                  maxLength={50}
                  value={customerName}
                  onChange={(event) => setCustomerName(event.target.value)}
                  placeholder={t('실명을 입력해 주세요')}
                />
              </label>
              <label>
                <span>{t('이메일')}</span>
                <input
                  type="email"
                  inputMode="email"
                  autoComplete="email"
                  value={customerEmail}
                  onChange={(event) => setCustomerEmail(event.target.value)}
                  placeholder="name@example.com"
                />
              </label>
              {!isPayPal && (
              <label>
                <span>{t('휴대폰 번호')}</span>
                <input
                  type="tel"
                  inputMode="tel"
                  autoComplete="tel"
                  maxLength={15}
                  value={customerPhone}
                  onChange={(event) => setCustomerPhone(formatPhoneNumber(event.target.value))}
                  placeholder={t('숫자만 입력')}
                />
              </label>
              )}
              <p>
                {isPayPal
                  ? t('결제 안내에 사용하며 도키랩스에는 별도로 저장하지 않습니다.')
                  : t('KG이니시스 결제창을 여는 데 사용하며 도키랩스에는 별도로 저장하지 않습니다.')}
              </p>
            </fieldset>

            <section className="recharge__consents" aria-label={t('결제 필수 동의')}>
              <div className="recharge__consents-head">
                <label className="recharge__agree recharge__agree--all">
                  <input
                    type="checkbox"
                    checked={agreed}
                    disabled={checkoutState === 'paying'}
                    onChange={(event) => setAgreedDocuments(
                      event.target.checked
                        ? new Set(PAYMENT_CONSENTS.map(([, document]) => document))
                        : new Set(),
                    )}
                  />
                  <span>{t('필수 항목 전체 동의')}</span>
                </label>
                <span>{t('각 항목을 따로 선택할 수 있어요')}</span>
              </div>
              <div className="recharge__consent-list">
                {PAYMENT_CONSENTS.map(([label, document]) => (
                  <div className="recharge__consent-row" key={document}>
                    <label className="recharge__agree">
                      <input
                        type="checkbox"
                        checked={agreedDocuments.has(document)}
                        disabled={checkoutState === 'paying'}
                        onChange={(event) => setAgreedDocuments((current) => {
                          const next = new Set(current)
                          if (event.target.checked) next.add(document)
                          else next.delete(document)
                          return next
                        })}
                      />
                      <span><b>{t('[필수]')}</b> {t(label)}</span>
                    </label>
                    <button type="button" className="recharge__consent-view" onClick={() => setPresentedDocument(document)}>
                      {t('보기')}
                    </button>
                  </div>
                ))}
              </div>
            </section>

            {error && <p className="recharge__error" role="alert">{error}</p>}
            {requiresIdentity && (
              <button
                type="button"
                className="recharge__verify"
                onClick={() => { close(); navigate('/identity-verification?returnTo=/my') }}
              >
                {t('본인인증 하러 가기')}
              </button>
            )}

            {!paymentAvailable && (
              <p className="recharge__unavailable" role="status">{t('현재 지역에서는 결제할 수 없어요')}</p>
            )}

            {paypalShown ? (
              <div className="recharge__paypal">
                <p>{t('아래 PayPal 버튼을 눌러 결제를 마쳐 주세요.')}</p>
                {checkoutState === 'paying' && <p>{t('결제 확인 중…')}</p>}
                {/* 포트원 SDK 가 이 요소를 찾아 PayPal 버튼을 그린다. 화면에 하나만 있어야 한다. */}
                <div className={PORTONE_UI_CONTAINER_CLASS} hidden={checkoutState === 'paying'} />
              </div>
            ) : (
              <button
                type="button"
                className="recharge__primary"
                disabled={!agreed || checkoutState === 'paying' || !paymentAvailable}
                onClick={() => void pay()}
              >
                {checkoutState === 'paying'
                  ? t('결제 확인 중…')
                  : `${formatCurrency(order?.total_amount ?? selected.priceWon, order?.currency ?? selected.currency, locale)} ${t(isPayPal ? 'PayPal로 결제하기' : isTestCardCheckout ? '테스트 결제하기' : '결제하기')}`}
              </button>
            )}
            <p className="recharge__secure">
              {isPayPal
                ? t('결제 정보는 도키랩스에 저장되지 않으며 포트원·PayPal 보안창에서 처리됩니다.')
                : t('결제 정보는 도키랩스에 저장되지 않으며 포트원·KG이니시스 보안창에서 처리됩니다.')}
            </p>
          </div>
        ) : null}
      </div>
      <TermsDocumentSheet document={presentedDocument} onClose={() => setPresentedDocument(null)} />
    </Sheet>
  )
}
