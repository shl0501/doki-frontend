import { useMemo, useState } from 'react'
import { Icon } from '../components/Icon'
import { Sheet } from '../components/Sheet'
import type { CallAction } from '../api/types'
import {
  callActionCategoryOptions,
  callActionTab,
  type CallActionCategory,
} from '../domain/callActionCategory'
import { useLocale } from '../i18n/LocaleProvider'
import { useActionCategories } from '../stores/remoteConfigStore'
import {
  GIRLFRIEND_REQUIRED,
  GIRLFRIEND_SECTION_LOCK,
  actionBadge,
  isGirlfriendLockedSheet,
  showsActionLock,
} from '../domain/callActionAccess'
import './CallActionSheet.css'

/**
 * 행동 시트. iOS `VideoCallView.actionSheet` 대응.
 *
 * 카드는 **모자이크(블러) 처리된 미리보기 + 무료/가격 표시**다. 잠긴 영상은
 * 서버가 원본 URL을 주지 않으므로 플레이어 대신 잠금 배경만 그린다.
 *
 * 미리보기는 `<video muted autoplay loop>` 를 블러로 덮는다. 카드가 17개까지 가는
 * 캐릭터가 있어서, 시트가 열려 있을 때만 마운트한다(Sheet 가 닫히면 통째로 사라진다).
 */
interface CallActionSheetProps {
  open: boolean
  actions: CallAction[]
  /** 응답 최상위 `locked_reason`. "girlfriend_required" 면 구역마다 자물쇠를 덮는다. */
  lockedReason?: string | null
  onClose: () => void
  onPick: (action: CallAction) => void
}

export function CallActionSheet({ open, actions, lockedReason = null, onClose, onPick }: CallActionSheetProps) {
  const { locale, t } = useLocale()
  // 탭 이름·설명·순서는 원격 설정 `action.categories`(현재 언어, 없으면 ko). 없으면 내장 네 구역.
  const remoteCategories = useActionCategories(locale)
  const categories = useMemo(() => callActionCategoryOptions(remoteCategories, t), [remoteCategories, t])
  const tabIds = useMemo(() => categories.map((option) => option.id), [categories])
  const firstCategory = actions[0] ? callActionTab(actions[0], tabIds) : tabIds[0]
  const [categorySelection, setCategorySelection] = useState<CallActionCategory | null>(null)
  const selectedCategory =
    categorySelection !== null && tabIds.includes(categorySelection) ? categorySelection : firstCategory
  const selectedOption = categories.find((option) => option.id === selectedCategory) ?? categories[0]
  const visibleActions = useMemo(
    () => actions.filter((action) => callActionTab(action, tabIds) === selectedCategory),
    [actions, selectedCategory, tabIds],
  )

  const close = () => {
    onClose()
  }

  // 여자친구 전(2026-10-21) — 탭·구역은 열린 때와 같고, 구역마다 목록 위에 큰 자물쇠를 덮는다.
  // 아래 카드는 흐리게만 보이고 눌러도 아무것도 하지 않는다.
  const girlfriendLocked = isGirlfriendLockedSheet(lockedReason, actions)

  const pick = (action: CallAction) => {
    if (girlfriendLocked) return
    onPick(action)
  }

  return (
    <Sheet open={open} onClose={close} detent="medium" tone="dark">
      <div className="action-sheet__head">
        <div>
          <h2>{t('action.title')}</h2>
          <p>{t('action.subtitle')}</p>
        </div>
        <button type="button" aria-label={t('action.closeAria')} onClick={close}><Icon name="close" size={22} /></button>
      </div>
      {actions.length === 0 && !girlfriendLocked ? (
        <div className="action-sheet__empty">
          <Icon name="auto_fix_high" size={34} />
          <p className="action-sheet__empty-title">{t('action.emptyTitle')}</p>
          <p className="action-sheet__empty-sub">{t('action.emptyMessage')}</p>
        </div>
      ) : (
        <div className="action-sheet__content">
          <div className="action-sheet__tabs" role="tablist" aria-label={t('action.tabsAria')}>
            {categories.map((option) => (
              <button
                key={option.id}
                type="button"
                role="tab"
                aria-selected={selectedCategory === option.id}
                className={selectedCategory === option.id ? 'is-selected' : undefined}
                onClick={() => setCategorySelection(option.id)}
              >
                <span>{option.title}</span>
              </button>
            ))}
          </div>
          <div
            className={`action-sheet__page${girlfriendLocked ? ' is-girlfriend-locked' : ''}`}
            role="tabpanel"
            aria-label={selectedOption.title}
          >
            <div className="action-sheet__page-body" aria-hidden={girlfriendLocked || undefined}>
            {visibleActions.length === 0 ? (
              // 잠긴 빈 구역은 "준비 중" 대신 자물쇠만 보인다.
              !girlfriendLocked && (
              <div className="action-sheet__category-empty">
                <span className="action-sheet__category-icon">
                  <Icon name={selectedCategory === 'private' ? 'favorite' : 'touch_app'} size={24} filled />
                </span>
                <p>{t('action.categoryEmpty')}</p>
                <span>{selectedOption.description}</span>
              </div>
              )
            ) : (
              <>
                <p className="action-sheet__description">{selectedOption.description}</p>
                <div className="action-sheet__grid">
                  {visibleActions.map((action) => {
                    // 사야 열리는 칸(프라이빗)만 가격을 단다. 가격 0(웹·해외 무료)과 여자친구에게 열린 칸은 무료.
                    const badge = actionBadge(action, selectedCategory === 'private')
                    const paid = badge.kind === 'price'
                    // 무료로 바로 열리는 칸에는 자물쇠를 달지 않는다 — 인증·연령 잠금과 유료 칸만 자물쇠다.
                    const lockedForReal = showsActionLock(action)
                    // 여자친구 전 잠금은 구역 자물쇠가 이미 말한다. 카드마다 자물쇠·가격을 또 달지 않는다.
                    const sectionLocked = girlfriendLocked || action.lock_reason === GIRLFRIEND_REQUIRED
                    return (
                      <button
                        key={action.id}
                        type="button"
                        className="action-card"
                        disabled={girlfriendLocked}
                        tabIndex={girlfriendLocked ? -1 : undefined}
                        onClick={() => pick(action)}
                      >
                        <span className="action-card__preview">
                          {action.url && <video src={action.url} muted playsInline preload="metadata" />}
                          <span className="action-card__mask" />
                          {lockedForReal && !sectionLocked && <Icon name="lock" size={22} />}
                          {!sectionLocked && <span className="action-card__badges">
                            <span className={`action-card__price${paid ? ' is-paid' : ''}`}>
                              {paid && <Icon name="diamond" size={9} filled bold />}
                              {badge.kind === 'price'
                                ? t('action.price', { n: badge.price })
                                : t(badge.kind === 'owned' ? 'action.owned' : 'common.free')}
                            </span>
                          </span>}
                        </span>
                        <span className="action-card__label truncate">{action.label}</span>
                      </button>
                    )
                  })}
                </div>
              </>
            )}
            </div>
            {girlfriendLocked && (
              <div className="action-sheet__section-lock" role="status">
                <span className="action-sheet__section-lock-icon"><Icon name="lock" size={40} filled /></span>
                <p>{t(GIRLFRIEND_SECTION_LOCK)}</p>
              </div>
            )}
          </div>
        </div>
      )}
    </Sheet>
  )
}
