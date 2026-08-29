import { Icon } from '../components/Icon'
import { Sheet } from '../components/Sheet'
import type { CallStageOption } from '../api/types'
import './WardrobeSheet.css'

/**
 * 통화 중에 세트(단계)를 갈아입는 시트. iOS `WardrobeSheet` 대응.
 *
 * 단계마다 의상·장소가 통째로 다르다. **사진 한 장으로 고른다** — 글자는 두지 않는다.
 * "썸타는 중" 같은 이름은 지금 뭘 고르는지 설명해 주지 못하고, 눈으로 보면 바로 아는
 * 것을 말로 덮을 뿐이다. 영상이 아니라 사진인 이유는 디코더다 — 카드 여러 장이 동시에
 * 뜨는 자리라 영상을 틀면 통화 영상과 다툰다.
 *
 * 잠긴 카드는 그레이스케일 + 자물쇠로 눕혀 둔다. 감추지 않는 이유는 "다음에 열린다"가
 * 보이는 편이 아무것도 없는 것보다 낫기 때문이다.
 */
interface WardrobeSheetProps {
  open: boolean
  stages: CallStageOption[]
  current: number | null
  onClose: () => void
  onPick: (index: number) => void
}

export function WardrobeSheet({ open, stages, current, onClose, onPick }: WardrobeSheetProps) {
  return (
    <Sheet open={open} onClose={onClose} detent="medium" tone="dark">
      <div className="wardrobe__carousel">
        {stages.map((option) => {
          const unlocked = option.unlocked ?? true
          const isCurrent = option.index === current
          const photo = option.photo_url ?? option.preview_url ?? null
          return (
            <button
              key={option.index}
              type="button"
              className={`wardrobe__card${isCurrent ? ' is-current' : ''}${unlocked ? '' : ' is-locked'}`}
              disabled={!unlocked}
              onClick={() => {
                // 지금 입고 있는 걸 다시 고르면 아무 일도 없다. 새로 받아 올 이유가 없다.
                if (isCurrent || !unlocked) return
                onPick(option.index)
              }}
            >
              {photo ? (
                <img src={photo} alt={option.label ?? `${option.index}단계`} />
              ) : (
                // 그 단계 사진이 아직 없다. 다른 단계 것을 이 단계인 척 보여 주지 않는다.
                <span className="wardrobe__blank" />
              )}
              {!unlocked && (
                <span className="wardrobe__lock">
                  <Icon name="lock" size={20} filled bold />
                </span>
              )}
            </button>
          )
        })}
      </div>
    </Sheet>
  )
}
