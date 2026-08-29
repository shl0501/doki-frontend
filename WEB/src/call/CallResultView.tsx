import { useState } from 'react'
import { HeartBurst } from '../components/HeartBurst'
import { Icon } from '../components/Icon'
import { RETRY_CREDIT_COST } from '../config/constants'
import { missionReward } from '../domain/callMission'
import { withParticle } from '../domain/korean'
import './CallResultView.css'

/**
 * 통화 결과. iOS `CallResultView` 대응.
 *
 * 결과 영상을 끝까지 보여준 뒤 축포와 함께 문구를 띄운다. 좌상단 뒤로가기는 영상이
 * 도는 동안에도 띄운다 — 재생이 끝났다는 신호가 안 오면 나갈 방법이 아예 없어진다.
 *
 * 영상은 iOS 번들의 `result_success.mp4` / `result_fail.mp4` 를 그대로 옮겨 왔다.
 * 못 받으면(`onError`) 곧바로 카드를 띄운다 — 검은 화면에 갇히지 않게.
 */
export type CallOutcome = 'success' | 'fail'

interface CallResultViewProps {
  outcome: CallOutcome
  characterName: string
  /** 이번 통화로 통과한 단계. 보상 문구와 다음 미션을 여기서 뽑는다. */
  stage: number
  onRetry: () => void
  /** 실패했을 때 프로필로 보낸다 — 뭘 좋아하는지 읽고 오라는 안내와 짝이다. */
  onProfile: () => void
  onClose: () => void
}

export function CallResultView({
  outcome,
  characterName,
  stage,
  onRetry,
  onProfile,
  onClose,
}: CallResultViewProps) {
  const [finished, setFinished] = useState(false)
  const [burst, setBurst] = useState(0)

  const reward = missionReward(stage)

  /** 영상이 끝난(또는 못 튼) 순간이 곧 카드가 뜨는 순간이다. 축포도 여기서 같이 튄다. */
  const reveal = () => {
    if (finished) return
    setFinished(true)
    if (outcome === 'success') setBurst((value) => value + 1)
  }

  return (
    <div className="call-result">
      <video
        className="call-result__video"
        src={outcome === 'success' ? '/media/call-result-success.mp4' : '/media/call-result-fail.mp4'}
        autoPlay
        muted
        playsInline
        preload="auto"
        onEnded={reveal}
        onError={reveal}
      />

      {finished && <div className="call-result__dim" />}

      <HeartBurst trigger={burst} />

      <button type="button" className="call-result__back icon-btn" aria-label="닫기" onClick={onClose}>
        <Icon name="chevron_left" size={18} bold />
      </button>

      {finished && (
        <div className="call-result__card fade-in">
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
            {outcome === 'success' && reward.next && (
              <button type="button" className="call-result__next" onClick={onRetry}>
                <Icon name={reward.next.icon} size={14} filled bold />
                <span className="call-result__next-text">
                  <small>다음 미션</small>
                  <strong>{reward.next.title}</strong>
                </span>
                <div className="spacer" />
                <span className="call-result__cost">
                  <Icon name="diamond" size={10} filled />
                  {RETRY_CREDIT_COST}
                </span>
              </button>
            )}

            {outcome === 'fail' && (
              <button type="button" className="call-result__retry" onClick={onRetry}>
                <Icon name="refresh" size={14} bold />
                <strong>다시 도전하기</strong>
                <div className="spacer" />
                <span className="call-result__cost">
                  <Icon name="diamond" size={10} filled />
                  {RETRY_CREDIT_COST}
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
