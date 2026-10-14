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
  const { locale, t } = useLocale()
  const hidden = isAffinityHidden(usedTurns, assessment?.lastTurn?.turnNo)
  const affinity = visibleAffinity(assessment, usedTurns)
  const progress = affinity ? Math.max(0, Math.min(100, (affinity.score / affinity.target) * 100)) : 0
  const delta = affinity?.lastTurn?.turnTotal ?? 0
  const category = affinity?.lastTurn?.topCategory
  const deltaLabel = delta === 0
    ? t('변화 없음')
    : `${category ? `${t(AFFINITY_CATEGORY_LABEL[category] ?? category)} ` : ''}${delta > 0 ? '+' : ''}${delta}`
  return (
    <div
      className="videocall__affinity"
      role={hidden ? "status" : "meter"}
      aria-label={hidden ? t('호감도, 아직 비밀') : affinity ? (locale === 'ko-KR' ? `호감도 ${affinity.score}, 목표 ${affinity.target}` : locale === 'ja-JP' ? `好感度 ${affinity.score}、目標 ${affinity.target}` : locale === 'hi-IN' ? `लगाव ${affinity.score}, लक्ष्य ${affinity.target}` : locale === 'es-ES' ? `Afinidad ${affinity.score}, objetivo ${affinity.target}` : `Affinity ${affinity.score}, target ${affinity.target}`) : t('호감도, 대화 후 반영')}
      aria-valuemin={hidden ? undefined : 0}
      aria-valuemax={hidden ? undefined : affinity?.target ?? 100}
      aria-valuenow={affinity?.score}
    >
      <div className="videocall__affinity-value">
        <Icon name="favorite" size={13} filled />
        <span>{t('호감도')}</span>
        {hidden ? <small>{t('아직 비밀')}</small> : affinity ? <><strong>{affinity.score}</strong><small>/ {affinity.target}{locale === 'ko-KR' ? '점' : locale === 'ja-JP' ? '点' : locale === 'hi-IN' ? ' अंक' : locale === 'es-ES' ? ' pts' : ''}</small></> : <small>{t('대화 후 반영')}</small>}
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
          {locale === 'ko-KR' ? `${affinity.lastTurn.turnNo}턴` : locale === 'ja-JP' ? `${affinity.lastTurn.turnNo}回目` : locale === 'hi-IN' ? `बारी ${affinity.lastTurn.turnNo}` : locale === 'es-ES' ? `Turno ${affinity.lastTurn.turnNo}` : `Turn ${affinity.lastTurn.turnNo}`} · {deltaLabel}
        </span>
      )}
    </div>
  )
}

