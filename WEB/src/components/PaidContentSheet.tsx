import { useEffect, useRef, useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { memberApi } from '../api/memberApi'
import { productApi } from '../api/productApi'
import { newPurchaseKey, purchaseFailureOf, type PaidOffer, type PurchaseFailure } from '../domain/paidContent'
import { useAdultLock } from '../hooks/useAdultLock'
import { useLocale } from '../i18n/LocaleProvider'
import { useAuthStore } from '../stores/authStore'
import { Avatar } from './Avatar'
import { Icon } from './Icon'
import { Sheet } from './Sheet'
import './PaidContentSheet.css'

/**
 * 유료 콘텐츠(숏츠 한 편 = 같은 게시글) 구매 시트.
 *
 * 무엇을 사는지(흐린 미리보기·캐릭터), 얼마인지, 사고 나면 얼마가 남는지를 한 화면에 둔다.
 * 잔액이 모자라면 구매 버튼 자리에 충전이 선다 — 눌러 보고 나서야 모자란 줄 알면 헛걸음이다.
 *
 * 숏츠와 게시글은 같은 콘텐츠라 한 번 사면 양쪽이 같이 열린다(서버가 숏츠 권한으로 판단).
 */
interface PaidContentSheetProps {
  open: boolean
  offer: PaidOffer | null
  /** 서버가 준 흐린 미리보기. 없으면 무늬만 깐다. */
  previewUrl: string | null
  characterName: string
  characterPhotoUrl: string | null
  isVideo: boolean
  onClose: () => void
  /** 산 뒤 — 부모가 원본 주소를 다시 받아 연다. */
  onPurchased: () => void
}

export function PaidContentSheet({
  open,
  offer,
  previewUrl,
  characterName,
  characterPhotoUrl,
  isVideo,
  onClose,
  onPurchased,
}: PaidContentSheetProps) {
  const { t } = useLocale()
  const navigate = useNavigate()
  const status = useAuthStore((state) => state.status)
  const signOut = useAuthStore((state) => state.signOut)
  const { requestAdultVerification } = useAdultLock()
  const isMember = status === 'member'

  const [balance, setBalance] = useState<number | null>(null)
  const [buying, setBuying] = useState(false)
  const [failure, setFailure] = useState<PurchaseFailure | null>(null)
  /** 시트를 열 때 한 번 만든다 — 같은 시트에서 다시 눌러도 한 번만 산다. */
  const purchaseKey = useRef(newPurchaseKey())

  useEffect(() => {
    if (!open) return
    purchaseKey.current = newPurchaseKey()
    if (!isMember) return
    const controller = new AbortController()
    memberApi
      .me(controller.signal)
      .then((me) => setBalance(me.credit_balance))
      .catch(() => setBalance(null))
    return () => controller.abort()
  }, [open, isMember])

  if (!offer) return null

  /** 닫을 때 비운다 — 다음에 열면 이전 글의 잔액·오류가 잠깐 보이지 않게. */
  const close = () => {
    setFailure(null)
    setBalance(null)
    onClose()
  }

  const short = balance !== null && balance < offer.price
  const after = balance !== null ? balance - offer.price : null

  const buy = async () => {
    if (buying) return
    setBuying(true)
    setFailure(null)
    try {
      await productApi.purchase(offer.productId, offer.price, offer.priceVersion, purchaseKey.current)
      setFailure(null)
      setBalance(null)
      onPurchased()
    } catch (error) {
      const next = purchaseFailureOf(error)
      if (next.kind === 'verify') {
        close()
        requestAdultVerification()
        return
      }
      if (next.kind === 'insufficient' && next.available !== null) setBalance(next.available)
      setFailure(next)
    } finally {
      setBuying(false)
    }
  }

  const login = () => {
    close()
    // 게스트 세션을 접으면 앱이 로그인 화면으로 돌아간다(GuestGate 와 같은 길).
    signOut()
  }

  const recharge = () => {
    close()
    navigate('/my')
  }

  const failureText = (() => {
    if (!failure) return null
    switch (failure.kind) {
      case 'insufficient':
        return t('paid.insufficient')
      case 'minor':
        return t('paid.minor')
      case 'priceChanged':
        return t('paid.priceChanged')
      case 'login':
        return t('paid.loginRequired')
      case 'other':
        return failure.message ?? t('paid.failed')
      default:
        return t('paid.failed')
    }
  })()

  return (
    <Sheet open={open} onClose={close} detent="auto" viewport>
      <div className="paid-sheet">
        <div className="paid-sheet__preview">
          {previewUrl ? <img src={previewUrl} alt="" /> : <div className="paid-sheet__preview-fallback" />}
          <span className="paid-sheet__preview-lock">
            <Icon name={isVideo ? 'play_arrow' : 'lock'} size={22} filled bold />
          </span>
        </div>

        <div className="paid-sheet__who">
          <Avatar url={characterPhotoUrl} name={characterName} size={28} />
          <span>{characterName}</span>
        </div>
        <h2 className="paid-sheet__title">{t(isVideo ? 'paid.sheetTitleVideo' : 'paid.sheetTitlePost')}</h2>
        <p className="paid-sheet__desc">{t('paid.sheetDesc')}</p>

        <dl className="paid-sheet__ledger">
          <div>
            <dt>{t('paid.price')}</dt>
            <dd className="is-price">
              <Icon name="toll" size={15} filled bold />
              {offer.price}
            </dd>
          </div>
          {isMember && (
            <>
              <div>
                <dt>{t('paid.balance')}</dt>
                <dd>{balance ?? '—'}</dd>
              </div>
              <div>
                <dt>{t('paid.after')}</dt>
                <dd className={short ? 'is-short' : undefined}>{after ?? '—'}</dd>
              </div>
            </>
          )}
        </dl>

        {failureText && (
          <p className="paid-sheet__error" role="alert">
            {failureText}
          </p>
        )}

        {!isMember ? (
          <button type="button" className="paid-sheet__primary pressable" onClick={login}>
            {t('paid.loginToBuy')}
          </button>
        ) : short || failure?.kind === 'insufficient' ? (
          <button type="button" className="paid-sheet__primary pressable" onClick={recharge}>
            <Icon name="add_card" size={17} filled bold />
            {t('paid.recharge')}
          </button>
        ) : (
          <button
            type="button"
            className="paid-sheet__primary pressable"
            onClick={() => void buy()}
            disabled={buying || balance === null || failure?.kind === 'minor'}
          >
            {buying ? <span className="spinner" style={{ width: 16, height: 16 }} aria-hidden="true" /> : <Icon name="lock_open" size={17} filled bold />}
            {offer.price} {t('paid.buyButton')}
          </button>
        )}
        <button type="button" className="paid-sheet__secondary" onClick={close}>
          {t('common.later')}
        </button>
      </div>
    </Sheet>
  )
}
