import { AutoPlayVideo } from '../../components/AutoPlayVideo'
import type { ExploreCharacter } from '../../api/types'
import { pickVariant } from '../../domain/mediaVariants'

/**
 * 스와이프 카드 한 장의 **배경만** 그린다(순수 표현 컴포넌트).
 *
 * 정보 패널은 카드가 아니라 덱 위에 따로 얹는다 — 카드가 날아가는 동안 글씨까지
 * 같이 날아가면 읽던 이름이 사라져 어지럽다. iOS 도 infoPanel 을 ZStack 바깥에 뒀다.
 *
 * 앞 카드만 재생한다. 뒤 카드는 미리 만들어져 버퍼링만 하고 멈춰 있다가, 스와이프로
 * 최상단에 올라온 뒤에야 처음부터 재생된다.
 */
interface SwipeCardProps {
  character: ExploreCharacter
  isFront: boolean
  style?: React.CSSProperties
}

export function SwipeCard({ character, isFront, style }: SwipeCardProps) {
  const src = pickVariant(character.variants, character.profile_video_url)

  return (
    <div className="swipe-card" style={style}>
      {src ? (
        <AutoPlayVideo
          src={src}
          isPlaying={isFront}
          loop
          muted
          poster={character.profile_photo_url}
          preload={isFront ? 'auto' : 'metadata'}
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
