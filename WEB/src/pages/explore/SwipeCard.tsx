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
  style?: React.CSSProperties
  /** 앞 카드의 날아가기 transition 이 끝났을 때(덱이 교체 시점으로 쓴다). */
  onTransitionEnd?: (event: React.TransitionEvent<HTMLDivElement>) => void
}

export function SwipeCard({ character, isFront, style, onTransitionEnd }: SwipeCardProps) {
  const src = pickExploreVariant(character.variants, character.profile_video_url)

  return (
    <div className="swipe-card" style={style} onTransitionEnd={onTransitionEnd}>
      {src ? (
        <AutoPlayVideo
          src={src}
          isPlaying={isFront}
          loop
          muted
          poster={character.profile_photo_url}
          // 느린 회선에서는 뒤 카드까지 auto 로 받으면 현재 영상과 대역폭을 다툰다.
          // 포스터는 즉시 보이고, 실제 영상은 앞 카드만 우선 다운로드한다.
          preload={isFront ? 'auto' : 'none'}
        />
      ) : character.profile_photo_url ? (
        <img src={character.profile_photo_url} alt="" />
      ) : (
        <div className="swipe-card__empty" />
      )}
      <div className="swipe-card__scrim" />
    </div>
  )
}
