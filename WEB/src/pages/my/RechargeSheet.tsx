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
import { PAYMENT_CONSENTS, type TermsDocumentId } from '../../domain/termsDocuments'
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
        badge: packages.length < 2 ? null : index === 1 ? 'common.popular' : index === packages.length - 1 ? 'recharge.badge.best' : null,
      }))
    const applyCatalogPolicy = (catalog: { paymentMethod: PaymentMethod; paymentAvailable: boolean }) => {
      setCatalogMethod(catalog.paymentMethod)
      setPaymentAvailable(catalog.paymentAvailable)
    }
    const loadRegular = () =>
      paymentApi.catalog(controller.signal).then((catalog) => {
        applyCatalogPolicy(catalog)
        setServerPackages(toPackages(catalog.packages))
      }).catch(() => {
        // 서버 가격표를 못 읽으면 유효한 app_config 폴백만 그대로 사용한다.
      })

    if (offerPackageId === null) {
      void loadRegular()
      return () => controller.abort()
    }

    // 특가 경로도 결제수단·결제 가능 여부는 상시 가격표 응답에서 받는다.
    void paymentApi.catalog(controller.signal).then(applyCatalogPolicy).catch(() => undefined)

    void preregisterApi.offers(controller.signal).then((offers) => {
      const packages = toPackages(offers).map((pack) => ({ ...pack, badge: null }))
      const claimed = packages.find((pack) => pack.id === offerPackageId)
      if (!claimed) {
        // 특가가 닫혔거나 상품이 내려갔다. 상시 가격표로 돌아가고 선택은 지운다.
        setNotice(t('recharge.offerUnavailable'))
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
      setNotice(t('recharge.offerLoadFailed'))
      return loadRegular()
    })
    return () => controller.abort()
    // 열릴 때 한 번 싣는다. 부모가 넘기는 콜백이 바뀌었다고 다시 싣지 않는다.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [open, locale, offerPackageId])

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
      setError(t('recharge.priceLoadFailed'))
      return
    }
  }

  const pay = async () => {
    if (!selected || !agreed || checkoutState === 'paying' || !paymentAvailable) return
    const name = customerName.trim()
    const email = customerEmail.trim()
    const phoneNumber = customerPhone.replace(/[^0-9]/g, '')
    if (name.length < 2) {
      setError(t('recharge.nameInvalid'))
      return
    }
    if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
      setError(t('recharge.emailInvalid'))
      return
    }
    // 휴대폰 번호는 국내 카드 결제창(KG이니시스)에만 필요하다. PayPal 은 PayPal 계정 정보를 쓴다.
    if (!isPayPal && !/^0\d{9,10}$/.test(phoneNumber)) {
      setError(t('recharge.phoneInvalid'))
      return
    }
    setCheckoutState('paying')
    setError(null)
    setRequiresIdentity(false)
    try {
      const packageId = Number.parseInt(selected.productId, 10)
      if (!Number.isFinite(packageId)) throw new Error(t('recharge.productInvalid'))
      const key = idempotencyKey ?? crypto.randomUUID()
      if (!idempotencyKey) setIdempotencyKey(key)

      let activeOrder = order
      if (!activeOrder) {
        await consentApi.recordAction('payment', key)
        activeOrder = await paymentApi.createOrder(packageId, key)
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
      setError(cause instanceof Error ? cause.message : t('recharge.startFailed'))
      setCheckoutState('confirming')
    }
  }

  async function completeOrder(paymentId: string) {
    const completion = await paymentApi.complete(paymentId)
    if (completion.status !== 'paid') {
      setError(completion.message ?? t('recharge.verifyPending'))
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
          setError(cause instanceof Error ? cause.message : t('recharge.verifyPending'))
          setCheckoutState('confirming')
        })
      },
      onFail: (failure) => {
        setError(isPortOneCancel(failure)
          ? t('recharge.paypalCancelled')
          : t('recharge.paypalFailed'))
        setCheckoutState('confirming')
      },
    }).catch(() => {
      paypalLoadedFor.current = null
      setPaypalOrderId(null)
      setError(t('recharge.paypalLoadFailed'))
    })
    // 주문이 바뀔 때만 다시 그린다. 입력값 변화로 버튼을 다시 그리지 않는다.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [paypalOrderId, order])

  const paypalShown = isPayPal && paypalOrderId !== null && order?.payment_id === paypalOrderId

  return (
    <Sheet
      open={open}
      onClose={close}
      title={t(checkoutState === 'selecting' ? 'recharge.title' : checkoutState === 'success' ? 'recharge.successTitle' : 'recharge.confirmTitle')}
      detent={checkoutState === 'selecting' ? 'medium' : 'large'}
    >
      <div className="recharge">
        {isTestCardCheckout && (
          <p className="recharge__test-notice" role="status">
            {t('recharge.testNotice')}
          </p>
        )}
        {checkoutState === 'selecting' ? (
          <>
            <p className="recharge__balance">{t('recharge.balance')} {formatNumber(balance)} {t('common.credit')}</p>
            {notice && <p className="recharge__notice">{notice}</p>}
            {!paymentAvailable && (
              <p className="recharge__unavailable" role="status">{t('recharge.regionUnavailable')}</p>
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
                  <span className="recharge__unit">{t('common.credit')}</span>
                  <span className="recharge__price">{pack.priceWon > 0 ? formatCurrency(pack.priceWon, pack.currency, locale) : t('payment.pricePending')}</span>
                  {pack.badge && <span className="recharge__badge">{t(pack.badge)}</span>}
                </button>
              ))}
            </div>
            <p className="recharge__expiry">{policy.expiry}</p>
          </>
        ) : checkoutState === 'success' && selected ? (
          <div className="recharge__success">
            <span>✓</span>
            <h3>{formatNumber(selected.credits)} {t('recharge.successHeadline')}</h3>
            <p>{t('recharge.successNote')}</p>
            <button type="button" className="recharge__primary" onClick={close}>{t('common.confirm')}</button>
          </div>
        ) : selected ? (
          <div className="recharge__checkout">
            <button type="button" className="recharge__back" disabled={checkoutState === 'paying'} onClick={() => { resetPayPal(); setCheckoutState('selecting') }}>
              {t('recharge.chooseAnother')}
            </button>

            <div className="recharge__order">
              <div><span>{t('payment.product')}</span><strong>{formatNumber(selected.credits)} {t('common.credit')}</strong></div>
              <div>
                <span>{t('payment.amount')}</span>
                <strong>
                  {order
                    ? formatCurrency(order.total_amount, order.currency, locale)
                    : formatCurrency(selected.priceWon, selected.currency, locale)}
                </strong>
              </div>
              <div><span>{t('recharge.validity')}</span><strong>{policy.validity}</strong></div>
            </div>
            <p className="recharge__refund">
              {policy.expiry}
              {' '}
              {policy.refund}
              {' '}
              <button type="button" onClick={() => setPresentedDocument('paymentTerms')}>{t('payment.viewRefundPolicy')}</button>
            </p>

            <fieldset className="recharge__customer" disabled={checkoutState === 'paying'}>
              <legend>{t('recharge.payerInfo')}</legend>
              <label>
                <span>{t('recharge.name')}</span>
                <input
                  type="text"
                  autoComplete="name"
                  maxLength={50}
                  value={customerName}
                  onChange={(event) => setCustomerName(event.target.value)}
                  placeholder={t('recharge.namePlaceholder')}
                />
              </label>
              <label>
                <span>{t('my.email')}</span>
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
                <span>{t('recharge.phone')}</span>
                <input
                  type="tel"
                  inputMode="tel"
                  autoComplete="tel"
                  maxLength={15}
                  value={customerPhone}
                  onChange={(event) => setCustomerPhone(formatPhoneNumber(event.target.value))}
                  placeholder={t('recharge.phonePlaceholder')}
                />
              </label>
              )}
              <p>
                {isPayPal
                  ? t('recharge.emailNote')
                  : t('recharge.phoneNote')}
              </p>
            </fieldset>

            <section className="recharge__consents" aria-label={t('payment.consentTitle')}>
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
                  <span>{t('payment.consentAll')}</span>
                </label>
                <span>{t('recharge.consentHint')}</span>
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
                      <span><b>{t('terms.requiredTag')}</b> {t(label)}</span>
                    </label>
                    <button type="button" className="recharge__consent-view" onClick={() => setPresentedDocument(document)}>
                      {t('common.view')}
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
                {t('identity.goVerify')}
              </button>
            )}

            {!paymentAvailable && (
              <p className="recharge__unavailable" role="status">{t('recharge.regionUnavailable')}</p>
            )}

            {paypalShown ? (
              <div className="recharge__paypal">
                <p>{t('recharge.paypalPrompt')}</p>
                {checkoutState === 'paying' && <p>{t('recharge.verifying')}</p>}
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
                  ? t('recharge.verifying')
                  : `${formatCurrency(order?.total_amount ?? selected.priceWon, order?.currency ?? selected.currency, locale)} ${t(isPayPal ? 'recharge.payWithPaypal' : isTestCardCheckout ? 'recharge.payTest' : 'payment.pay')}`}
              </button>
            )}
            <p className="recharge__secure">
              {isPayPal
                ? t('recharge.secureNotePaypal')
                : t('recharge.secureNoteInicis')}
            </p>
          </div>
        ) : null}
      </div>
      <TermsDocumentSheet document={presentedDocument} onClose={() => setPresentedDocument(null)} />
    </Sheet>
  )
}
