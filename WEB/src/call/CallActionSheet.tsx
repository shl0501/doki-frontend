import { useMemo, useState } from 'react'
import { Icon } from '../components/Icon'
import { Sheet } from '../components/Sheet'
import type { CallAction } from '../api/types'
import {
  CALL_ACTION_CATEGORIES,
  callActionCategory,
  type CallActionCategory,
} from '../domain/callActionCategory'
import { usePrice } from '../stores/remoteConfigStore'
import { useLocale } from '../i18n/LocaleProvider'
import './CallActionSheet.css'

/**
 * 행동 시트. iOS `VideoCallView.actionSheet` 대응.
 *
 * 카드는 **모자이크(블러) 처리된 미리보기 + 무료/가격·성인 배지**다 — 해금 UI 의 자리이고,
 * 지금은 눌러도 크레딧이 빠지지 않는다. 유료 가격은 서버 app_config(price.call_action_cost) 단일값이다
 * (iOS priceFor) — 행동별 차등이 필요해지면 키를 늘린다. 없으면 0.
 *
 * 미리보기는 `<video muted autoplay loop>` 를 블러로 덮는다. 카드가 17개까지 가는
 * 캐릭터가 있어서, 시트가 열려 있을 때만 마운트한다(Sheet 가 닫히면 통째로 사라진다).
 */
interface CallActionSheetProps {
  open: boolean
  actions: CallAction[]
  onClose: () => void
  onPick: (action: CallAction) => void
}

export function CallActionSheet({ open, actions, onClose, onPick }: CallActionSheetProps) {
  const { t } = useLocale()
  const price = usePrice('call_action_cost')
  const firstCategory = actions[0] ? callActionCategory(actions[0]) : 'aegyo'
  const [categorySelection, setCategorySelection] = useState<CallActionCategory | null>(null)
  const selectedCategory = categorySelection ?? firstCategory
  const selectedOption = CALL_ACTION_CATEGORIES.find((option) => option.id === selectedCategory)!
  const visibleActions = useMemo(
    () => actions.filter((action) => callActionCategory(action) === selectedCategory),
    [actions, selectedCategory],
  )

  const close = () => {
    setCategorySelection(null)
    onClose()
  }

  const pick = (action: CallAction) => {
    setCategorySelection(null)
    onPick(action)
  }

  return (
    <Sheet open={open} onClose={close} detent="medium" tone="dark">
      <div className="action-sheet__head">
        <div>
          <h2>{t('특별 행동')}</h2>
          <p>{t('보고 싶은 순간을 골라보세요')}</p>
        </div>
        <button type="button" aria-label={t('행동 닫기')} onClick={close}><Icon name="close" size={22} /></button>
      </div>
      {actions.length === 0 ? (
        <div className="action-sheet__empty">
          <Icon name="auto_fix_high" size={34} />
          <p className="action-sheet__empty-title">{t('아직 준비된 행동이 없어요')}</p>
          <p className="action-sheet__empty-sub">{t('이 캐릭터의 고유 행동은 곧 추가될 예정이에요')}</p>
        </div>
      ) : (
        <div className="action-sheet__content">
          <div className="action-sheet__tabs" role="tablist" aria-label={t('특별 행동 구역')}>
            {CALL_ACTION_CATEGORIES.map((option) => (
              <button
                key={option.id}
                type="button"
                role="tab"
                aria-selected={selectedCategory === option.id}
                className={selectedCategory === option.id ? 'is-selected' : undefined}
                onClick={() => setCategorySelection(option.id)}
              >
                <span>{t(option.title)}</span>
              </button>
            ))}
          </div>
          <div className="action-sheet__page" role="tabpanel" aria-label={t(selectedOption.title)}>
            {visibleActions.length === 0 ? (
              <div className="action-sheet__category-empty">
                <span className="action-sheet__category-icon">
                  <Icon name={selectedCategory === 'private' ? 'favorite' : 'touch_app'} size={24} filled />
                </span>
                <p>{t('아직 준비 중이에요')}</p>
                <span>{t(selectedOption.description)}</span>
              </div>
            ) : (
              <>
                <p className="action-sheet__description">{t(selectedOption.description)}</p>
                <div className="action-sheet__grid">
                  {visibleActions.map((action) => {
                    const paid = action.access_tier === 'paid'
                    const adult = action.audience_rating === 'ADULT'
                    return (
                      <button key={action.id} type="button" className="action-card" onClick={() => pick(action)}>
                        <span className="action-card__preview">
                          <video src={action.url} muted playsInline preload="metadata" />
                          <span className="action-card__mask" />
                          <span className="action-card__badges">
                            {adult && <span className="action-card__adult">19+</span>}
                            <span className={`action-card__price${paid ? ' is-paid' : ''}`}>
                              {paid && <Icon name="diamond" size={9} filled bold />}
                              {paid ? price : '무료'}
                            </span>
                          </span>
                        </span>
                        <span className="action-card__label truncate">{action.label}</span>
                      </button>
                    )
                  })}
                </div>
              </>
            )}
          </div>
        </div>
      )}
    </Sheet>
  )
}
