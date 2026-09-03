import { useState } from 'react'
import { HeartBurst } from '../components/HeartBurst'
import { Icon } from '../components/Icon'
import { missionReward } from '../domain/callMission'
import { withParticle } from '../domain/korean'
import { usePrice } from '../stores/remoteConfigStore'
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
  /** 이번 통화로 통과한 단계. 보상 문구를 여기서 뽑는다. */
  stage: number
  /** 이어서 갈 단계 이름. 마지막 단계였으면 null 이고, 그러면 넘어가기 버튼도 없다. */
  nextStageName: string | null
  onRetry: () => void
  /** 성공했을 때 다음 단계로 통화를 새로 건다. */
  onNextStage: () => void
  /** 실패했을 때 프로필로 보낸다 — 뭘 좋아하는지 읽고 오라는 안내와 짝이다. */
  onProfile: () => void
  onClose: () => void
}

export function CallResultView({
  outcome,
  videoUrl,
  characterName,
  stage,
  nextStageName,
  onRetry,
  onNextStage,
  onProfile,
  onClose,
}: CallResultViewProps) {
  const [finished, setFinished] = useState(false)
  const [burst, setBurst] = useState(0)
  /** 서버 영상이 안 틀리면 번들로 한 번 더 시도한다. */
  const [useFallbackVideo, setUseFallbackVideo] = useState(videoUrl === null)
  // 재도전 비용은 서버 app_config(price.call_retry_cost)가 원본이다.
  const retryCost = usePrice('call_retry_cost')

  const reward = missionReward(stage)
  const bundled =
    outcome === 'success' ? '/media/call-result-success.mp4' : '/media/call-result-fail.mp4'
  const src = useFallbackVideo || !videoUrl ? bundled : videoUrl

  /** 영상이 끝났을 때와 건너뛰기가 같은 길로 들어온다 — 가드가 있어 두 번 뜨지 않는다. */
  const reveal = () => {
    if (finished) return
    setFinished(true)
    if (outcome === 'success') setBurst((value) => value + 1)
  }

  return (
    <div className="call-result" data-theme="dark">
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

      <HeartBurst trigger={burst} />

      <button type="button" className="call-result__back icon-btn" aria-label="닫기" onClick={onClose}>
        <Icon name="chevron_left" size={18} bold />
      </button>

      {!finished && (
        <button type="button" className="call-result__skip" onClick={reveal}>
          <Icon name="skip_next" size={13} filled bold />
          결과 바로 보기
        </button>
      )}

      {/* 결과 공개 — iOS spring(0.5, 0.75) + scale(0.86)+opacity 전이 근사 */}
      {finished && (
        <div className="call-result__card call-result__card--reveal">
          <div className="call-result__headline">
            <Icon
              name={outcome === 'success' ? 'favorite' : 'heart_broken'}
              size={40}
              filled
              bold
              className={outcome === 'success' ? 'call-result__icon is-success' : 'call-result__icon'}
            />
            <h1>{outcome === 'success' ? '미션 성공!' : '이번엔 아쉽게 됐어요'}</h1>
            <p>
              {outcome === 'success' ? (
                reward.unlocked
              ) : (
                <>
                  프로필에서 {withParticle(characterName, '이', '가')} 좋아하는 걸 알아보고,
                  <br />그 이야기를 꺼내면 호감을 얻기 훨씬 쉬워요
                </>
              )}
            </p>
          </div>

          <div className="call-result__actions">
            {outcome === 'success' && nextStageName && (
              <button type="button" className="call-result__next" onClick={onNextStage}>
                <Icon name="arrow_outward" size={16} filled bold />
                <span className="call-result__next-text">
                  <strong>다음 스테이지로 넘어가기</strong>
                  <small>{nextStageName}</small>
                </span>
                <div className="spacer" />
              </button>
            )}

            {outcome === 'fail' && (
              <button type="button" className="call-result__retry" onClick={onRetry}>
                <Icon name="refresh" size={14} bold />
                <strong>다시 도전하기</strong>
                <div className="spacer" />
                <span className="call-result__cost">
                  <Icon name="diamond" size={10} filled />
                  {retryCost}
                </span>
              </button>
            )}

            {outcome === 'fail' ? (
              <button type="button" className="call-result__ghost" onClick={onProfile}>
                <Icon name="badge" size={14} filled bold />
                프로필 보러가기
              </button>
            ) : (
              <button type="button" className="call-result__ghost" onClick={onClose}>
                나중에
              </button>
            )}
          </div>
        </div>
      )}
    </div>
  )
}
