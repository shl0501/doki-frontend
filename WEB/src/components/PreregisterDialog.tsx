import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { createPortal } from 'react-dom'
import { ApiError } from '../api/client'
import { paymentApi, type CreditPackageOffer } from '../api/paymentApi'
import { preregisterApi } from '../api/preregisterApi'
import { formatCurrency } from '../domain/money'
import { maskPhone, normalizePhone } from '../domain/phone'
import { discountPercent, preregisterOffer, viewFor } from '../domain/preregisterOffer'
import type { TermsDocumentId } from '../domain/termsDocuments'
import { useLocale } from '../i18n/LocaleProvider'
import { useRemoteInt } from '../stores/remoteConfigStore'
import { usePricingStore } from '../stores/pricingStore'
import { Icon } from './Icon'
import './PreregisterDialog.css'

interface PreregisterDialogProps {
  open: boolean
  onClose: () => void
  /** 고른 상품으로 결제하러 간다. 로그인 여부는 부른 쪽이 안다. */
  onCheckout: (packageId: number) => void
  onShowDocument: (document: TermsDocumentId) => void
  /** 앱 전용 기능(채팅·모닝콜)에서 왔을 때 창 맨 위에 얹는 안내. 이미 번역된 문구다. */
  notice?: string | null
}

type Step = 'form' | 'offer' | 'registered'

/**
 * 앱 출시 알림 사전신청 창. 신청을 마치면 그 자리에서 특가를 **한 번** 보여 준다.
 *
 * 특가는 띄우는 순간 "봤다"고 적는다(`preregisterOffer.markOfferShown`). 닫을 때 적으면
 * 새로고침으로 빠져나간 사람에게 다시 열려서, 창에 적은 "닫으면 다시 볼 수 없다"가
 * 거짓이 된다.
 */
export function PreregisterDialog({ open, ...rest }: PreregisterDialogProps) {
  // 닫혀 있을 때는 몸통을 아예 올리지 않는다. 열 때마다 새로 올라와 저장된 상태로 첫 화면을 정한다.
  if (!open) return null
  return <PreregisterDialogBody {...rest} />
}

function PreregisterDialogBody({
  onClose,
  onCheckout,
  onShowDocument,
  notice = null,
}: Omit<PreregisterDialogProps, 'open'>) {
  const { locale, t } = useLocale()
  // 결제하러 가던 사람은 부른 쪽이 먼저 걸러 낸다. 여기 오는 건 신청 전이거나 이미 신청한 사람이다.
  const [step, setStep] = useState<Step>(() =>
    viewFor(preregisterOffer.read(), Date.now()) === 'form' ? 'form' : 'registered',
  )
  const [contact, setContact] = useState('')
  const [agreed, setAgreed] = useState(false)
  const [marketingAgreed, setMarketingAgreed] = useState(false)
  const [submitting, setSubmitting] = useState(false)
  const [error, setError] = useState<string | null>(null)
  /**
   * 무엇이 빠져 막혔는지. 버튼 위 작은 글씨 하나로는 "눌러도 아무 일이 없다"로 읽혔다 —
   * 빠진 칸 자체를 빨갛게 칠하고 그 칸으로 데려간다.
   */
  const [invalid, setInvalid] = useState<'contact' | 'consent' | null>(null)
  const contactRef = useRef<HTMLInputElement | null>(null)
  const consentRef = useRef<HTMLDivElement | null>(null)

  /**
   * 같은 칸을 다시 눌러도 흔들리게 애니메이션을 처음부터 다시 건다. key 를 바꿔 다시 그리면
   * 입력칸이 새로 만들어져 포커스와 입력 중인 글자를 잃는다(실제로 첫 글자만 남았다).
   */
  const shake = (element: HTMLElement | null) => {
    if (!element) return
    element.classList.remove('is-shaking')
    void element.offsetWidth
    element.classList.add('is-shaking')
  }
  const [offers, setOffers] = useState<CreditPackageOffer[]>([])
  const [regular, setRegular] = useState<CreditPackageOffer | null>(null)
  const [selectedId, setSelectedId] = useState<number | null>(null)
  const [confirmingClose, setConfirmingClose] = useState(false)
  // 화면에 적는 보너스 수량. 신청 응답이 오면 서버가 그때 약속한 값으로 바꾼다.
  const configuredBonus = useRemoteInt('promo.preregister.bonus_credits', 0)
  /** 신청 응답. 보너스를 받을 수 있는 번호였는지와 그 번호(가려서 보여 준다). */
  const [bonus, setBonus] = useState<{ credits: number; phone: string | null } | null>(null)
  const bonusCredits = bonus?.credits ?? configuredBonus
  const bonusAmount = bonusCredits.toLocaleString(locale)
  /** 숫자가 문장 가운데 들어가 말마다 어순이 달라서 통째로 적는다. */
  const bonusPromise =
    locale === 'ko-KR'
      ? `휴대폰 번호로 신청하면 ${bonusAmount} 크레딧을 드려요`
      : locale === 'ja-JP'
        ? `携帯番号で登録すると ${bonusAmount} クレジットをプレゼント`
        : locale === 'hi-IN' ? `मोबाइल नंबर से पंजीकरण करें और ${bonusAmount} क्रेडिट पाएँ` : locale === 'es-ES' ? `Regístrate con tu número de celular y recibe ${bonusAmount} créditos` : `Sign up with your phone number and get ${bonusAmount} credits`
  /**
   * 신청 뒤 창 맨 위에 거는 말. 보너스는 신청한 번호로 본인인증을 마쳐야 나간다 —
   * 번호만 적어서 받게 하면 남의 번호를 적어 남의 보너스를 가져간다.
   */
  const maskedPhone = bonus?.phone ? maskPhone(bonus.phone) : ''
  const bonusStatus = bonus?.phone
    ? locale === 'ko-KR'
      ? `나중에 ${maskedPhone} 번호로 본인인증하면 ${bonusAmount} 크레딧을 드려요`
      : locale === 'ja-JP'
        ? `あとで ${maskedPhone} の番号で本人確認すると ${bonusAmount} クレジットをプレゼント`
        : locale === 'hi-IN' ? `बाद में ${maskedPhone} से पहचान सत्यापन करें और ${bonusAmount} क्रेडिट पाएँ` : locale === 'es-ES' ? `Verifica tu identidad con ${maskedPhone} más tarde y recibe ${bonusAmount} créditos` : `Verify your identity with ${maskedPhone} later and get ${bonusAmount} credits`
    : locale === 'ko-KR'
      ? `보너스 ${bonusAmount} 크레딧은 휴대폰 번호로 신청한 분께 드려요`
      : locale === 'ja-JP'
        ? `ボーナス ${bonusAmount} クレジットは携帯番号で登録した方が対象です`
        : locale === 'hi-IN' ? `${bonusAmount} क्रेडिट का बोनस मोबाइल नंबर से पंजीकरण करने वालों के लिए है` : locale === 'es-ES' ? `El bono de ${bonusAmount} créditos es para quienes se registran con número de celular` : `The ${bonusAmount}-credit bonus is for sign-ups with a phone number`

  const showOffers = useCallback(async () => {
    try {
      // 해외 무료 접속자에게는 특가(결제)를 보이지 않는다 — 신청 완료로 끝낸다.
      await usePricingStore.getState().load()
      if (usePricingStore.getState().freeAccess) {
        setStep('registered')
        return
      }
      const [offerList, regularList] = await Promise.all([
        preregisterApi.offers(),
        paymentApi.packages().catch(() => []),
      ])
      if (offerList.length === 0) {
        setStep('registered')
        return
      }
      // 정가는 상시 상품 가운데 크레딧당 값이 가장 싼 것으로 잡는다. 비싼 쪽과 견주면
      // 할인율이 부풀려진다.
      const priced = regularList.filter((item) => (item.price ?? 0) > 0 && item.credits > 0)
      priced.sort((a, b) => (a.price ?? 0) / a.credits - (b.price ?? 0) / b.credits)
      setRegular(priced[0] ?? null)
      setOffers(offerList)
      setSelectedId(offerList[Math.min(1, offerList.length - 1)].id)
      preregisterOffer.markOfferShown()
      setStep('offer')
    } catch {
      setStep('registered')
    }
  }, [])

  const submit = async () => {
    const value = contact.trim()
    if (value.length < 3) {
      setError(null)
      setInvalid('contact')
      shake(contactRef.current)
      contactRef.current?.focus()
      contactRef.current?.scrollIntoView({ block: 'center', behavior: 'smooth' })
      return
    }
    if (!agreed) {
      setError(null)
      setInvalid('consent')
      shake(consentRef.current)
      consentRef.current?.scrollIntoView({ block: 'center', behavior: 'smooth' })
      return
    }
    setInvalid(null)
    setSubmitting(true)
    setError(null)
    try {
      const result = await preregisterApi.submit({ contact: value, marketingAgreed, locale })
      preregisterOffer.markRegistered()
      setBonus({
        credits: result.bonus_credits,
        phone: result.bonus_eligible ? normalizePhone(value) : null,
      })
      await showOffers()
    } catch (cause) {
      setError(
        cause instanceof ApiError || cause instanceof Error
          ? cause.message
          : t('신청하지 못했어요. 잠시 후 다시 시도해 주세요.'),
      )
    } finally {
      setSubmitting(false)
    }
  }

  const requestClose = useCallback(() => {
    if (submitting) return
    // 신청을 이미 마친 사람은 잃을 것이 없다. 묻지 않고 닫는다.
    if (step === 'registered' || (step === 'form' && !contact.trim() && !agreed && !marketingAgreed)) {
      onClose()
      return
    }
    setConfirmingClose(true)
  }, [agreed, contact, marketingAgreed, onClose, step, submitting])

  // 특가가 떠 있는 동안 탭을 닫거나 새로고침하면 특가는 다시 열리지 않는다. 브라우저가 한 번 묻게 한다.
  // 상품을 고른 뒤에는 묻지 않는다 — 고른 상품은 남아 있고, 카카오 로그인은 이 페이지를 떠나야 한다.
  const [claimed, setClaimed] = useState(false)
  useEffect(() => {
    if (step !== 'offer' || claimed) return undefined
    const onBeforeUnload = (event: BeforeUnloadEvent) => {
      event.preventDefault()
      event.returnValue = ''
    }
    window.addEventListener('beforeunload', onBeforeUnload)
    return () => window.removeEventListener('beforeunload', onBeforeUnload)
  }, [claimed, step])

  useEffect(() => {
    const onKey = (event: KeyboardEvent) => {
      if (event.key !== 'Escape') return
      // 닫을지 묻는 중이면 Esc 는 "계속 보기"다. 한 번 더 눌렀다고 닫히면 안 된다.
      if (confirmingClose) setConfirmingClose(false)
      else requestClose()
    }
    window.addEventListener('keydown', onKey)
    const previousOverflow = document.body.style.overflow
    document.body.style.overflow = 'hidden'
    return () => {
      window.removeEventListener('keydown', onKey)
      document.body.style.overflow = previousOverflow
    }
  }, [confirmingClose, requestClose])

  const best = useMemo(() => {
    let bestId: number | null = null
    let bestPercent = 0
    for (const offer of offers) {
      const percent = discountPercent(
        { credits: offer.credits, price: offer.price ?? 0 },
        regular ? { credits: regular.credits, price: regular.price ?? 0 } : null,
      )
      if (percent > bestPercent) {
        bestPercent = percent
        bestId = offer.id
      }
    }
    return bestId
  }, [offers, regular])

  const selected = offers.find((offer) => offer.id === selectedId) ?? null

  return createPortal(
    <div className="prereg-root">
      <button type="button" className="prereg-scrim" aria-label={t('닫기')} onClick={requestClose} />
      <div className="prereg" role="dialog" aria-modal="true" aria-labelledby="prereg-title">
        <button type="button" className="prereg__close" aria-label={t('닫기')} onClick={requestClose}>
          <Icon name="close" size={20} bold />
        </button>

        {step === 'form' && (
          <div className="prereg__body">
            <img
              className="prereg__app-icon"
              src="/images/promo/app-icon.webp"
              alt=""
              width={58}
              height={58}
            />
            {notice && (
              <p className="prereg__notice" role="note">
                <Icon name="smartphone" size={16} filled />
                <span>{notice}</span>
              </p>
            )}
            <h2 id="prereg-title">{t('핑 PING 앱, 출시되면 알려드릴게요')}</h2>
            <p className="prereg__lead">
              {t('앱은 지금 출시를 준비하고 있어요. 연락처를 남겨 주시면 스토어에 올라오는 날 가장 먼저 알려드립니다.')}
            </p>
            {bonusCredits > 0 && (
              <p className="prereg__bonus">
                <Icon name="bolt" size={18} filled bold color="#ff9f43" />
                <span>{bonusPromise}</span>
              </p>
            )}

            <label className={`prereg__field${invalid === 'contact' ? ' is-invalid' : ''}`}>
              <span>{t('연락처')}</span>
              <input
                ref={contactRef}
                aria-invalid={invalid === 'contact'}
                type="text"
                inputMode="text"
                autoComplete="tel"
                maxLength={200}
                value={contact}
                placeholder={t('휴대폰 번호 또는 이메일')}
                onChange={(event) => {
                  setContact(event.target.value)
                  if (invalid === 'contact') setInvalid(null)
                }}
                onKeyDown={(event) => {
                  if (event.key === 'Enter') void submit()
                }}
              />
              {invalid === 'contact' && (
                <em className="prereg__invalid" role="alert">
                  {t('연락받을 이메일이나 휴대폰 번호를 적어 주세요.')}
                </em>
              )}
            </label>

            <div ref={consentRef} className={`prereg__consents${invalid === 'consent' ? ' is-invalid' : ''}`}>
              {invalid === 'consent' && (
                <em className="prereg__invalid" role="alert">
                  {t('필수 항목에 동의해야 신청할 수 있어요.')}
                </em>
              )}
              <label className="prereg__consent">
                <input
                  type="checkbox"
                  checked={agreed}
                  aria-invalid={invalid === 'consent'}
                  onChange={(event) => {
                    setAgreed(event.target.checked)
                    if (event.target.checked && invalid === 'consent') setInvalid(null)
                  }}
                />
                <span>
                  <b>{t('[필수]')}</b> {t('개인정보 수집·이용 및 출시 알림 수신 동의')}
                </span>
              </label>
              <p className="prereg__consent-detail">
                {t('수집 항목: 입력한 연락처 · 이용 목적: 앱 출시 알림 발송 · 보유 기간: 출시 알림을 보낼 때까지(최대 1년), 동의를 철회하면 바로 삭제합니다. 동의하지 않으면 사전신청을 할 수 없습니다.')}{' '}
                <button type="button" onClick={() => onShowDocument('privacyPolicy')}>
                  {t('개인정보처리방침')}
                </button>
              </p>
              <label className="prereg__consent">
                <input
                  type="checkbox"
                  checked={marketingAgreed}
                  onChange={(event) => setMarketingAgreed(event.target.checked)}
                />
                <span>
                  <b className="is-optional">{t('[선택]')}</b> {t('이벤트·혜택 등 광고성 정보 수신 동의')}
                </span>
              </label>
            </div>

            {error && <p className="prereg__error" role="alert">{error}</p>}

            <button type="button" className="prereg__primary" disabled={submitting} onClick={() => void submit()}>
              {submitting ? t('신청하는 중…') : t('사전신청하기')}
            </button>
            <p className="prereg__teaser">
              <Icon name="redeem" size={14} filled />
              {t('신청을 마치면 신청자 전용 크레딧 특가를 한 번 보여 드려요.')}
            </p>
            {bonusCredits > 0 && (
              <p className="prereg__fineprint prereg__fineprint--center">
                {t('보너스는 신청한 번호로 본인인증을 마치면 회원 한 명에게 한 번 지급됩니다.')}
              </p>
            )}
          </div>
        )}

        {step === 'offer' && (
          <div className="prereg__body">
            <span className="prereg__done">
              <Icon name="check_circle" size={16} filled />
              {t('사전신청이 완료됐어요')}
            </span>
            {bonus !== null && bonus.credits > 0 && (
              <div className={`prereg__verify${bonus.phone ? '' : ' is-muted'}`}>
                <span className="prereg__verify-icon" aria-hidden="true">
                  <Icon name={bonus.phone ? 'verified_user' : 'info'} size={22} filled />
                </span>
                <div>
                  <strong>{bonusStatus}</strong>
                  {bonus.phone && (
                    <span>{t('본인인증은 로그인한 뒤 MY 화면이나 결제할 때 할 수 있어요.')}</span>
                  )}
                </div>
              </div>
            )}
            <h2 id="prereg-title">{t('신청자 전용 크레딧 특가')}</h2>
            <p className="prereg__lead">
              {t('이 가격은 지금 이 창에서만 결제할 수 있어요. 창을 닫으면 다시 볼 수 없습니다.')}
            </p>

            <div className="prereg__offers" role="radiogroup" aria-label={t('특가 상품')}>
              {offers.map((offer) => {
                const percent = discountPercent(
                  { credits: offer.credits, price: offer.price ?? 0 },
                  regular ? { credits: regular.credits, price: regular.price ?? 0 } : null,
                )
                const regularPrice =
                  regular && percent > 0
                    ? Math.round(((regular.price ?? 0) / regular.credits) * offer.credits)
                    : null
                return (
                  <button
                    key={offer.id}
                    type="button"
                    role="radio"
                    aria-checked={offer.id === selectedId}
                    className={`prereg__offer${offer.id === selectedId ? ' is-selected' : ''}`}
                    onClick={() => setSelectedId(offer.id)}
                  >
                    {offer.id === best && offers.length > 1 && (
                      <span className="prereg__offer-badge">{t('가장 큰 할인')}</span>
                    )}
                    <span className="prereg__offer-credits">
                      <Icon name="bolt" size={14} filled bold color="#ff9f43" />
                      <strong>{offer.credits.toLocaleString(locale)}</strong>
                      {t('크레딧')}
                    </span>
                    <span className="prereg__offer-price">
                      {formatCurrency(offer.price ?? 0, offer.currency, locale)}
                    </span>
                    {regularPrice !== null && (
                      <span className="prereg__offer-compare">
                        <s>{formatCurrency(regularPrice, offer.currency, locale)}</s>
                        <em>-{percent}%</em>
                      </span>
                    )}
                  </button>
                )
              })}
            </div>

            <button
              type="button"
              className="prereg__primary"
              disabled={!selected}
              onClick={() => {
                if (!selected) return
                preregisterOffer.claim(selected.id)
                setClaimed(true)
                onCheckout(selected.id)
              }}
            >
              {selected
                ? `${formatCurrency(selected.price ?? 0, selected.currency, locale)} ${t('결제하기')}`
                : t('상품을 골라 주세요')}
            </button>
            <p className="prereg__fineprint">
              {regular
                ? t('할인율은 상시 판매가(크레딧당 값)와 견준 것입니다. 가격은 부가가치세를 포함합니다.')
                : t('가격은 부가가치세를 포함합니다.')}{' '}
              {t('결제하려면 로그인과 본인인증이 필요하며, 고른 상품은 24시간 동안 결제할 수 있습니다.')}{' '}
              {t('충전한 크레딧은 결제한 시점부터 1년 이내에 사용할 수 있으며, 기간 안에 사용하지 않은 크레딧은 소멸됩니다.')}{' '}
              {t('사용하지 않은 크레딧은 구매 후 7일 이내 전액 환불됩니다.')}{' '}
              <button type="button" onClick={() => onShowDocument('paymentTerms')}>
                {t('환불 규정 보기')}
              </button>
            </p>
            <button type="button" className="prereg__secondary" onClick={requestClose}>
              {t('특가 없이 닫기')}
            </button>
          </div>
        )}

        {step === 'registered' && (
          <div className="prereg__body prereg__body--center">
            <span className="prereg__mark" aria-hidden="true">
              <Icon name="notifications_active" size={28} filled />
            </span>
            {notice && (
              <p className="prereg__notice" role="note">
                <Icon name="smartphone" size={16} filled />
                <span>{notice}</span>
              </p>
            )}
            <h2 id="prereg-title">{t('사전신청이 완료됐어요')}</h2>
            <p className="prereg__lead">
              {t('앱이 스토어에 올라오면 남겨 주신 연락처로 알려드릴게요. 그때까지는 웹에서 그대로 이용하실 수 있어요.')}
            </p>
            {bonus !== null && bonus.credits > 0 && (
              <div className={`prereg__verify${bonus.phone ? '' : ' is-muted'}`}>
                <span className="prereg__verify-icon" aria-hidden="true">
                  <Icon name={bonus.phone ? 'verified_user' : 'info'} size={22} filled />
                </span>
                <div>
                  <strong>{bonusStatus}</strong>
                </div>
              </div>
            )}
            <button type="button" className="prereg__primary" onClick={onClose}>
              {t('확인')}
            </button>
          </div>
        )}
      </div>

      {confirmingClose && (
        <div className="prereg-leave" role="alertdialog" aria-modal="true" aria-labelledby="prereg-leave-title">
          <button
            type="button"
            className="prereg-leave__scrim"
            aria-label={t('계속 보기')}
            onClick={() => setConfirmingClose(false)}
          />
          <div className="prereg-leave__card">
            <span className="prereg-leave__mark" aria-hidden="true">
              <Icon name={step === 'offer' ? 'local_offer' : 'notifications'} size={26} filled />
            </span>
            {step === 'offer' ? (
              <>
                <strong id="prereg-leave-title">{t('특가 창을 닫을까요?')}</strong>
                <p>{t('닫으면 이 가격은 다시 볼 수 없어요. 사전신청은 그대로 유지됩니다.')}</p>
                {selected && (
                  <span className="prereg-leave__deal">
                    <Icon name="bolt" size={14} filled bold color="#ff9f43" />
                    <b>{selected.credits.toLocaleString(locale)}</b> {t('크레딧')}
                    <i>{formatCurrency(selected.price ?? 0, selected.currency, locale)}</i>
                  </span>
                )}
              </>
            ) : (
              <>
                <strong id="prereg-leave-title">{t('사전신청을 그만둘까요?')}</strong>
                <p>{t('신청을 마치면 앱 출시 알림과 신청자 전용 크레딧 특가를 받을 수 있어요.')}</p>
              </>
            )}
            <button type="button" className="prereg-leave__stay" onClick={() => setConfirmingClose(false)}>
              {step === 'offer' ? t('특가 계속 보기') : t('계속 신청하기')}
            </button>
            <button
              type="button"
              className="prereg-leave__go"
              onClick={() => {
                setConfirmingClose(false)
                onClose()
              }}
            >
              {t('닫기')}
            </button>
          </div>
        </div>
      )}
    </div>,
    document.body,
  )
}
