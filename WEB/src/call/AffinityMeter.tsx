import { isAffinityHidden, visibleAffinity } from './affinityVisibility'
import { Icon } from '../components/Icon'
import { useLocale } from '../i18n/LocaleProvider'
import type { StreamAffinity } from '../domain/conversationTurnState'

const AFFINITY_CATEGORY_LABEL: Record<string, string> = {
  INTEREST: 'affinity.category.interest',
  CARE: 'affinity.category.care',
  CHARM: 'affinity.category.charm',
  SINCERITY: 'affinity.category.sincerity',
  CERTAINTY: 'affinity.category.certainty',
}

export function AffinityMeter({ affinity: assessment, usedTurns }: { affinity: StreamAffinity | null; usedTurns: number }) {
  const { t } = useLocale()
  const hidden = isAffinityHidden(usedTurns, assessment?.lastTurn?.turnNo)
  const affinity = visibleAffinity(assessment, usedTurns)
  const progress = affinity ? Math.max(0, Math.min(100, (affinity.score / affinity.target) * 100)) : 0
  const delta = affinity?.lastTurn?.turnTotal ?? 0
  const category = affinity?.lastTurn?.topCategory
  // 아는 범주만 번역하고, 표에 없는 서버 범주는 그대로 보인다.
  const categoryLabel = category ? (Object.hasOwn(AFFINITY_CATEGORY_LABEL, category) ? t(AFFINITY_CATEGORY_LABEL[category]) : category) : null
  const deltaLabel = delta === 0
    ? t('affinity.noChange')
    : `${categoryLabel ? `${categoryLabel} ` : ''}${delta > 0 ? '+' : ''}${delta}`
  return (
    <div
      className="videocall__affinity"
      role={hidden ? "status" : "meter"}
      aria-label={hidden ? t('affinity.hiddenAria') : affinity ? t('affinity.valueAria', { score: affinity.score, target: affinity.target }) : t('affinity.pendingAria')}
      aria-valuemin={hidden ? undefined : 0}
      aria-valuemax={hidden ? undefined : affinity?.target ?? 100}
      aria-valuenow={affinity?.score}
    >
      <div className="videocall__affinity-value">
        <Icon name="favorite" size={13} filled />
        <span>{t('affinity.label')}</span>
        {hidden ? <small>{t('affinity.hidden')}</small> : affinity ? <><strong>{affinity.score}</strong><small>{t('affinity.outOf', { target: affinity.target })}</small></> : <small>{t('affinity.pending')}</small>}
      </div>
      {!hidden && <div className="videocall__affinity-track" aria-hidden="true">
        <i style={{ width: `${progress}%` }} />
        <span className="videocall__affinity-pointer" style={{ left: `clamp(9px, ${progress}%, calc(100% - 9px))` }}>
          <Icon name="favorite" size={10} filled />
        </span>
        <span className="videocall__affinity-goal"><Icon name="favorite" size={11} filled /></span>
      </div>}
      {affinity?.lastTurn && (
        <span key={affinity.lastTurn.turnNo} className={`videocall__affinity-delta${delta < 0 ? ' is-negative' : ''}`}>
          {t('affinity.turn', { n: affinity.lastTurn.turnNo })} · {deltaLabel}
        </span>
      )}
    </div>
  )
}

