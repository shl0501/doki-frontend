import { useEffect, useRef, useState } from 'react'
import { Icon } from '../components/Icon'
import { Sheet } from '../components/Sheet'
import type { CallStageOption } from '../api/types'
import { useDragScroll } from '../hooks/useDragScroll'
import { useLocale } from '../i18n/LocaleProvider'
import './WardrobeSheet.css'

/**
 * 통화 중에 세트(단계)를 갈아입는 시트. iOS `WardrobeSheet` 대응.
 *
 * 단계마다 의상·장소가 통째로 다르다. **사진 한 장으로 고른다** — 글자는 두지 않는다.
 * 영상이 아니라 사진인 이유는 디코더다 — 카드 여러 장이 동시에 뜨는 자리라 영상을 틀면 통화
 * 영상과 다툰다. 스냅 캐러셀이고, 가운데를 벗어난 카드는 물러나 있게(scale .88 / opacity .55)
 * 해 초점을 하나로 묶는다. 잠긴 카드는 채도를 빼고 눕혀 둔다 — "다음에 열린다"가 보이는 편이
 * 아무것도 없는 것보다 낫다.
 */
interface WardrobeSheetProps {
  open: boolean
  stages: CallStageOption[]
  current: number | null
  onClose: () => void
  onPick: (index: number) => void
}

export function WardrobeSheet({ open, stages, current, onClose, onPick }: WardrobeSheetProps) {
  const { locale } = useLocale()
  const track = useRef<HTMLDivElement | null>(null)
  const trackDrag = useDragScroll<HTMLDivElement>('x')
  const [centered, setCentered] = useState<number | null>(null)

  // 열리면 지금 입고 있는 카드를 가운데로.
  useEffect(() => {
    if (!open) return
    const node = track.current
    const target = current ?? stages[0]?.index ?? null
    setCentered(target)
    if (!node || target === null) return
    const card = node.querySelector<HTMLElement>(`[data-stage="${target}"]`)
    if (card) node.scrollLeft = card.offsetLeft - (node.clientWidth - card.clientWidth) / 2
  }, [open, current, stages])

  const onScroll = () => {
    const node = track.current
    if (!node) return
    const center = node.scrollLeft + node.clientWidth / 2
    let best: { index: number; distance: number } | null = null
    for (const card of node.querySelectorAll<HTMLElement>('[data-stage]')) {
      const distance = Math.abs(card.offsetLeft + card.clientWidth / 2 - center)
      const index = Number.parseInt(card.dataset.stage ?? '0', 10)
      if (!best || distance < best.distance) best = { index, distance }
    }
    if (best && best.index !== centered) setCentered(best.index)
  }

  return (
    <Sheet open={open} onClose={onClose} detent="medium" tone="dark">
      <div className="wardrobe__carousel" ref={track} onScroll={onScroll} {...trackDrag}>
        {stages.map((option) => {
          const unlocked = option.unlocked ?? true
          const isCurrent = option.index === current
          const isCentered = option.index === centered
          const photo = option.photo_url ?? option.preview_url ?? null
          return (
            <button
              key={option.index}
              type="button"
              data-stage={option.index}
              className={`wardrobe__card${isCurrent ? ' is-current' : ''}${unlocked ? '' : ' is-locked'}${
                isCentered ? ' is-centered' : ''
              }`}
              disabled={!unlocked}
              onClick={() => {
                // 지금 입고 있는 걸 다시 고르면 아무 일도 없다. 새로 받아 올 이유가 없다.
                if (isCurrent || !unlocked) return
                onPick(option.index)
              }}
            >
              {photo ? (
                <img src={photo} alt={option.label ?? (locale === 'ko-KR' ? `${option.index}단계` : locale === 'ja-JP' ? `ステージ ${option.index}` : locale === 'hi-IN' ? `स्टेज ${option.index}` : locale === 'es-ES' ? `Etapa ${option.index}` : `Stage ${option.index}`)} />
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
