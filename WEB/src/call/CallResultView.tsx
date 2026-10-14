import { useEffect, useState, type CSSProperties } from 'react'
import { Icon } from '../components/Icon'
import { missionReward } from '../domain/callMission'
import { withParticle } from '../domain/korean'
import { usePrice } from '../stores/remoteConfigStore'
import { useFreeAccess } from '../stores/pricingStore'
import { useLocale } from '../i18n/LocaleProvider'
import './CallResultView.css'

/**
 * 통화 결과. iOS `CallResultView` 대응.
 *
 * 결과 영상을 끝까지 보여준 뒤 축포와 함께 문구를 띄운다. 좌상단 뒤로가기는 영상이
 * 도는 동안에도 띄운다 — 재생이 끝났다는 신호가 안 오면 나갈 방법이 아예 없어진다.
 * 우하단 "결과 바로 보기"는 영상을 끝까지 안 보고도 결과를 여는 길이다(영상은 뒤에서
 * 계속 흐른다).
 *
 * 영상은 서버가 준 `result_video_url`(캐릭터·단계별 결말)이 우선이고, 없거나 못 틀면
 * iOS 번들에서 옮겨 온 `result_success.mp4` / `result_fail.mp4` 로 떨어진다.
 */
export type CallOutcome = 'success' | 'fail'

interface CallResultViewProps {
  outcome: CallOutcome
  /** 서버가 준 결말 영상. null 이면 번들 기본 영상으로 떨어진다. */
  videoUrl: string | null
  characterName: string
  profilePhotoUrl: string | null
  /** 이번 통화로 통과한 단계. 보상 문구를 여기서 뽑는다. */
  stage: number
  onRetry: () => void
  /** 성공했을 때 CLEAR/UNLOCK 연출을 보여 줄 단계 선택 화면으로 돌아간다. */
  onNextStage: () => void
  /** 실패했을 때 프로필로 보낸다 — 뭘 좋아하는지 읽고 오라는 안내와 짝이다. */
  onProfile: () => void
  onClose: () => void
}

export function CallResultView({
  outcome,
  videoUrl,
  characterName,
  profilePhotoUrl,
  stage,
  onRetry,
  onNextStage,
  onProfile,
  onClose,
}: CallResultViewProps) {
  const { locale, t } = useLocale()
  const [finished, setFinished] = useState(false)
  /** 서버 영상이 안 틀리면 번들로 한 번 더 시도한다. */
  const [useFallbackVideo, setUseFallbackVideo] = useState(videoUrl === null)
  // 재도전 비용은 서버 app_config(price.call_retry_cost)가 원본이다.
  const retryCost = usePrice('call_retry_cost')
  // 해외 무료 접속자에게는 비용 표시를 감춘다.
  const freeAccess = useFreeAccess()

  const reward = missionReward(stage)
  const isFinalStage = reward.next === null
  const bundled =
    outcome === 'success' ? '/media/call-result-success.mp4' : '/media/call-result-fail.mp4'
  const src = useFallbackVideo || !videoUrl ? bundled : videoUrl

  /** 영상이 끝났을 때와 건너뛰기가 같은 길로 들어온다 — 가드가 있어 두 번 뜨지 않는다. */
  const reveal = () => {
    if (finished) return
    setFinished(true)
  }

  const [showGirlfriendReveal, setShowGirlfriendReveal] = useState(false)
  const [transitioning, setTransitioning] = useState(false)

  // iOS와 같은 박자: 성공 공개 후 일반 단계는 선택 화면의 CLEAR/UNLOCK 연출로,
  // 마지막 단계는 여자친구 전환 화면으로 자동 이동한다.
  useEffect(() => {
    if (!finished || outcome !== 'success') return
    const fade = window.setTimeout(() => setTransitioning(true), 1900)
    const timer = window.setTimeout(() => {
      if (isFinalStage) setShowGirlfriendReveal(true)
      else onNextStage()
    }, 2700)
    return () => { window.clearTimeout(fade); window.clearTimeout(timer) }
  }, [finished, isFinalStage, onNextStage, outcome])

  if (showGirlfriendReveal) {
    return (
      <GirlfriendReveal
        characterName={characterName}
        profilePhotoUrl={profilePhotoUrl}
        onClose={onClose}
      />
    )
  }

  return (
    <div className={`call-result${outcome === 'success' ? ' is-success' : ''}`} data-theme="dark">
      <video
        key={src}
        className="call-result__video"
        src={src}
        autoPlay
        muted
        playsInline
        preload="auto"
        onEnded={reveal}
        onError={() => {
          // 서버 영상이 죽었으면 번들로 갈아탄다. 번들마저 못 틀면 바로 카드를 연다.
          if (!useFallbackVideo && videoUrl) setUseFallbackVideo(true)
          else reveal()
        }}
      />

      {finished && <div className="call-result__dim" />}

      {finished && outcome === 'success' && <div className="call-result__halo" aria-hidden="true"><i /><i /><i />{Array.from({ length: 24 }, (_, index) => <span key={index} style={{ '--particle': index } as CSSProperties}><Icon name="favorite" size={12 + index % 4 * 3} filled /></span>)}</div>}
      {transitioning && <div className="call-result__transition" role="status"><Icon name="favorite" size={64} filled /><strong>{t(isFinalStage ? '우리 이야기가 시작돼요' : '새로운 이야기가 열려요')}</strong></div>}

      <button type="button" className="call-result__back icon-btn" aria-label={t('닫기')} onClick={onClose}>
        <Icon name="chevron_left" size={18} bold />
      </button>

      {!finished && (
        <button type="button" className="call-result__skip" onClick={reveal}>
          <Icon name="skip_next" size={13} filled bold />
          {t('결과 바로 보기')}
        </button>
      )}

      {/* 결과 공개 — iOS spring(0.5, 0.75) + scale(0.86)+opacity 전이 근사 */}
      {finished && (
        <div className="call-result__card call-result__card--reveal">
          <div className="call-result__headline">
            <Icon
              name={outcome === 'success' ? 'favorite' : 'heart_broken'}
              size={outcome === 'success' ? 88 : 40}
              filled
              bold
              className={outcome === 'success' ? 'call-result__icon is-success' : 'call-result__icon'}
            />
            <h1>{t(outcome === 'success' ? '미션 성공!' : '이번엔 아쉽게 됐어요')}</h1>
            <p>
              {outcome === 'success' ? (
                t(reward.unlocked)
              ) : (
                <>
                  {locale === 'ko-KR' ? (
                    <>프로필에서 {withParticle(characterName, '이', '가')} 좋아하는 걸 알아보고,<br />그 이야기를 꺼내면 호감을 얻기 훨씬 쉬워요</>
                  ) : locale === 'ja-JP' ? (
                    <>{characterName}のプロフィールで好きなものを確認して、<br />その話題から始めると距離を縮めやすくなります。</>
                  ) : locale === 'hi-IN' ? (<>उनकी पसंद जानने के लिए {characterName} की प्रोफ़ाइल देखें।<br />इन बातों का ज़िक्र करने से करीब आना आसान होता है।</>) : locale === 'es-ES' ? (<>Revisa el perfil de {characterName} para conocer sus gustos.<br />Hablar de eso hace mucho más fácil acercarse.</>) : (
                    <>Check {characterName}&apos;s profile for their interests.<br />Bringing them up makes it much easier to grow closer.</>
                  )}
                </>
              )}
            </p>
          </div>

          <div className="call-result__actions">
            {outcome === 'fail' && (
              <button type="button" className="call-result__retry" onClick={onRetry}>
                <Icon name="refresh" size={14} bold />
                <strong>{t('다시 도전하기')}</strong>
                <div className="spacer" />
                {!freeAccess && (
                  <span className="call-result__cost">
                    <Icon name="diamond" size={10} filled />
                    {retryCost}
                  </span>
                )}
              </button>
            )}

            {outcome === 'fail' && (
              <button type="button" className="call-result__ghost" onClick={onProfile}>
                <Icon name="badge" size={14} filled bold />
                {t('프로필 보러가기')}
              </button>
            )}
          </div>
        </div>
      )}
    </div>
  )
}

const girlfriendBenefits = [
  ['call', '언제든 통화', '더 편하게, 더 가까이'],
  ['auto_awesome', '특별한 순간', '통화 속 새로운 모습'],
  ['sunny', '아침 인사', '앱에서 모닝콜로 시작하는 하루'],
  ['smart_display', '둘만의 영상', '우리 사이에만 열린 장면'],
] as const

export function GirlfriendReveal({ characterName, profilePhotoUrl, onClose }: {
  characterName: string
  profilePhotoUrl: string | null
  onClose: () => void
}) {
  const { t } = useLocale()
  const [ready, setReady] = useState(false)
  useEffect(() => {
    const timer = window.setTimeout(() => setReady(true), 2100)
    return () => window.clearTimeout(timer)
  }, [])
  return (
    <div className="girlfriend-reveal" data-theme="dark">
      {profilePhotoUrl && <img className="girlfriend-reveal__photo" src={profilePhotoUrl} alt={characterName} />}
      <div className="girlfriend-reveal__shade" />
      <div className="relationship-bloom" aria-hidden="true">
        <span /><span />
        {Array.from({ length: 24 }, (_, index) => <i key={index} style={{ '--particle': index } as CSSProperties} />)}
      </div>
      <button className="girlfriend-reveal__close" type="button" aria-label={t('닫기')} onClick={onClose}><Icon name="close" size={22} /></button>
      <div className="girlfriend-reveal__content">
        <header><p>{t('우리의 첫날')}</p><h1>{t('오늘부터,')}<br />{t('우리.')}</h1><div>{t('여자친구가 되었어요.')}<br />{t('서로의 하루에 조금 더 가까이.')}</div></header>
        <div className="girlfriend-reveal__details" data-ready={ready} aria-hidden={!ready}>
          <div className="girlfriend-reveal__benefit-list">
            {girlfriendBenefits.map(([icon, title, detail]) => <div className="girlfriend-reveal__benefit" key={title}>
              <Icon name={icon} size={22} /><strong>{t(title)}</strong><p>{t(detail)}</p>
            </div>)}
          </div>
          <button type="button" disabled={!ready} onClick={onClose}>{t('우리 이야기 시작하기')}<Icon name="arrow_forward" size={20} /></button>
        </div>
      </div>
    </div>
  )
}
