import { AdultLockOverlay } from '../../components/AdultLockOverlay'
import { AutoPlayVideo } from '../../components/AutoPlayVideo'
import type { ExploreCharacter } from '../../api/types'
import { pickExploreVariant } from '../../domain/mediaVariants'

/**
 * 스와이프 카드 한 장의 **배경만** 그린다(순수 표현 컴포넌트).
 *
 * 정보 패널은 카드가 아니라 덱의 overlay 로 얹는다 — 카드가 날아가는 동안 글씨는 같이 옅어지되
 * 카드와 같이 회전·이동하지는 않는다(iOS infoPanel 은 ZStack 바깥에서 frontOpacity 만 공유한다).
 *
 * 앞 카드만 재생한다. 뒤 카드는 미리 만들어져 버퍼링만 하고 멈춰 있다가, 스와이프로
 * 최상단에 올라온 뒤에야 처음부터 재생된다.
 */
interface SwipeCardProps {
  character: ExploreCharacter
  isFront: boolean
  /** 성인 캐릭터인데 인증 전 — 영상은 세워 두고 흐림 막이 덮는다. */
  locked?: boolean
  style?: React.CSSProperties
  /** 앞 카드의 날아가기 transition 이 끝났을 때(덱이 교체 시점으로 쓴다). */
  onTransitionEnd?: (event: React.TransitionEvent<HTMLDivElement>) => void
}

export function SwipeCard({ character, isFront, locked = false, style, onTransitionEnd }: SwipeCardProps) {
  const src = pickExploreVariant(character.variants, character.profile_video_url)

  return (
    <div className="swipe-card" style={style} onTransitionEnd={onTransitionEnd}>
      {src ? (
        <AutoPlayVideo
          src={src}
          // 잠긴 카드는 틀지 않는다 — 흐려도 움직임은 내용을 알린다.
          isPlaying={isFront && !locked}
          loop
          muted
          poster={character.profile_photo_url}
          // 다음 카드 한 장은 뒤에 마운트된 동안 미리 버퍼링한다. 예전처럼 그 뒤의
          // 여러 장까지 별도 요청하지는 않으므로 현재 영상과의 과도한 경합은 피하면서,
          // 승격된 뒤에야 다운로드를 시작해 전환마다 멈칫하던 현상을 없앤다.
          preload="auto"
        />
      ) : character.profile_photo_url ? (
        <img src={character.profile_photo_url} alt="" />
      ) : (
        <div className="swipe-card__empty" />
      )}
      <div className="swipe-card__scrim" />
      {/* 인증 버튼은 덱 overlay(정보 판)에 있다 — 카드 위 막은 안내까지만. */}
      {locked && <AdultLockOverlay />}
    </div>
  )
}
