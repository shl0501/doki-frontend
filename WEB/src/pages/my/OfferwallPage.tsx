import { useCallback, useEffect, useRef, useState } from 'react'
import { Navigate, useNavigate, useSearchParams } from 'react-router-dom'
import { memberApi } from '../../api/memberApi'
import { offerwallApi } from '../../api/offerwallApi'
import { Icon } from '../../components/Icon'
import { ScreenHeader } from '../../components/ScreenHeader'
import { earnedCredits, type OfferwallProvider } from '../../domain/offerwall'
import { useLocale } from '../../i18n/LocaleProvider'
import { useAuthStore } from '../../stores/authStore'
import { useFreeAccess } from '../../stores/pricingStore'
import { useToastStore } from '../../stores/toastStore'
import './OfferwallPage.css'

/** 열린 충전소는 주소에 둔다(`?p=<provider>`) — 브라우저 뒤로가기가 목록으로 돌아오게. */
const OPEN_PARAM = 'p'
/** 창 포커스로 잔액을 다시 읽는 최소 간격. */
const FOCUS_REFRESH_GAP_MS = 3000

/**
 * 무료 크레딧 충전소(`/my/credits/free`). 서버가 내려준 충전소를 고르면 그 페이지를 앱 안 iframe 으로 연다.
 *
 * 크레딧 지급은 광고 네트워크 → 서버 콜백이다. 웹은 돌아왔을 때(충전소를 닫거나 창에 다시 포커스가
 * 오면) `/members/me` 로 잔액을 다시 읽고, 늘었으면 알린다. MY 로 돌아가면 MY 가 다시 읽는다.
 *
 * 게스트·해외 무료 접속자·기능 꺼짐(빈 목록, 구버전 서버 404 포함)은 MY 로 돌려보낸다 — 딥링크도 막는다.
 */
export default function OfferwallPage() {
  const isMember = useAuthStore((state) => state.status === 'member')
  const freeAccess = useFreeAccess()
  if (!isMember || freeAccess) return <Navigate to="/my" replace />
  return <OfferwallBody />
}

function OfferwallBody() {
  const { locale, t } = useLocale()
  const navigate = useNavigate()
  const [searchParams, setSearchParams] = useSearchParams()
  const [providers, setProviders] = useState<OfferwallProvider[] | null>(null)
  const [balance, setBalance] = useState<number | null>(null)
  const balanceRef = useRef<number | null>(null)
  /** 이 화면에서 목록 → 충전소로 push 했는가. 그렇다면 닫기는 히스토리 뒤로가기다. */
  const pushedRef = useRef(false)

  const openId = searchParams.get(OPEN_PARAM)
  const opened = openId && providers ? providers.find((item) => item.provider === openId) ?? null : null

  useEffect(() => {
    const controller = new AbortController()
    void offerwallApi
      .providers(controller.signal)
      .then(setProviders)
      .catch(() => {
        // 취소만 여기로 온다(언마운트).
      })
    return () => controller.abort()
  }, [])

  /** 잔액을 다시 읽는다. 처음 읽은 뒤로 늘었으면 토스트로 알린다. 실패는 조용히 넘긴다. */
  const refreshBalance = useCallback(async () => {
    try {
      const profile = await memberApi.me()
      const earned = earnedCredits(balanceRef.current, profile.credit_balance)
      balanceRef.current = profile.credit_balance
      setBalance(profile.credit_balance)
      if (earned > 0) useToastStore.getState().show(t('offerwall.earned', { n: earned }), 'bolt')
    } catch {
      // 잔액은 MY 로 돌아가면 다시 읽는다.
    }
  }, [t])

  useEffect(() => {
    // 잔액은 응답이 온 뒤 비동기로 바뀐다(동기 setState 가 아니다).
    // oxlint-disable-next-line react/set-state-in-effect
    void refreshBalance()
  }, [refreshBalance])

  // 충전소를 새 창으로 열었다가 돌아오는 경우 — 창 포커스·탭 복귀 때 다시 읽는다.
  // iframe 안팎을 누를 때마다 focus 가 다시 오므로 몇 초에 한 번만 읽는다.
  useEffect(() => {
    let lastAt = 0
    const refreshSoon = () => {
      const now = Date.now()
      if (now - lastAt < FOCUS_REFRESH_GAP_MS) return
      lastAt = now
      void refreshBalance()
    }
    const onFocus = () => refreshSoon()
    const onVisibility = () => {
      if (document.visibilityState === 'visible') refreshSoon()
    }
    window.addEventListener('focus', onFocus)
    document.addEventListener('visibilitychange', onVisibility)
    return () => {
      window.removeEventListener('focus', onFocus)
      document.removeEventListener('visibilitychange', onVisibility)
    }
  }, [refreshBalance])

  // 충전소를 닫고 목록으로 돌아올 때 다시 읽는다(브라우저 뒤로가기 포함).
  const wasOpenRef = useRef(false)
  useEffect(() => {
    const isOpen = opened !== null
    if (wasOpenRef.current && !isOpen) void refreshBalance()
    wasOpenRef.current = isOpen
  }, [opened, refreshBalance])

  const openProvider = (provider: OfferwallProvider) => {
    pushedRef.current = true
    setSearchParams({ [OPEN_PARAM]: provider.provider })
  }

  const closeProvider = () => {
    if (pushedRef.current) {
      pushedRef.current = false
      navigate(-1)
      return
    }
    setSearchParams({}, { replace: true })
  }

  // 꺼졌으면(빈 목록) 이 화면은 없다.
  if (providers !== null && providers.length === 0) return <Navigate to="/my" replace />

  if (opened) {
    return (
      <div className="offerwall offerwall--open">
        <ScreenHeader
          title={opened.title}
          onBack={closeProvider}
          right={
            <a
              className="offerwall__external"
              href={opened.url}
              target="_blank"
              rel="noopener noreferrer"
            >
              <Icon name="open_in_new" size={14} bold />
              {t('offerwall.openExternal')}
            </a>
          }
        />
        <p className="offerwall__frame-hint">{t('offerwall.frameHint')}</p>
        {/* 충전소는 다른 오리진이라 allow-same-origin 이 우리 오리진을 넘겨주지 않는다 — 충전소 자신의
            쿠키·저장소(로그인·진행 상태)를 살릴 뿐이다. 둘 다 없으면 대부분의 충전소가 동작하지 않는다. */}
        <iframe
          key={opened.provider}
          className="offerwall__frame"
          src={opened.url}
          title={opened.title}
          // 충전소가 앱 자체를 다른 곳으로 보내지 못하게 top-navigation 은 주지 않는다.
          // 앱 설치·외부 미션은 새 창(popup)으로 열린다.
          // oxlint-disable-next-line react/iframe-missing-sandbox -- 위 주석: 다른 오리진이라 안전하다
          sandbox="allow-scripts allow-same-origin allow-forms allow-popups allow-popups-to-escape-sandbox"
          allow="clipboard-write"
        />
      </div>
    )
  }

  return (
    <div className="offerwall">
      <ScreenHeader title={t('offerwall.title')} />
      <main className="offerwall__body">
        {balance !== null && (
          <div className="offerwall__balance">
            <span>{t('payment.remainingCredits')}</span>
            <b>{balance.toLocaleString(locale)} {t('common.credit')}</b>
          </div>
        )}

        <div className="offerwall__notice">
          <Icon name="info" size={18} />
          <p>{t('offerwall.notice')}</p>
        </div>

        {providers === null ? (
          <div className="offerwall__state"><div className="spinner" /></div>
        ) : (
          <div className="offerwall__list">
            {providers.map((provider) => (
              <button
                key={provider.provider}
                type="button"
                className="offerwall__provider"
                onClick={() => openProvider(provider)}
              >
                <span className="offerwall__provider-icon">
                  <Icon name="redeem" size={20} filled bold />
                </span>
                <span className="offerwall__provider-text">
                  <strong className="truncate">{provider.title}</strong>
                  <span>{t('offerwall.providerSub')}</span>
                </span>
                <Icon name="chevron_right" size={14} bold color="var(--secondary-text)" />
              </button>
            ))}
          </div>
        )}
      </main>
    </div>
  )
}
