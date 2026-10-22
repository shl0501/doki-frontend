import { useCallback, useEffect, useMemo, useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { Icon } from '../../components/Icon'
import { conversationApi } from '../../api/conversationApi'
import { openVideoCall } from '../../call/openVideoCall'
import type { ConversationRow } from '../../api/types'
import { stageShortLabel } from '../../domain/callStage'
import { conversationTimeLabel } from '../../domain/dates'
import { useStageStore } from '../../stores/stageStore'
import { useGirlfriendStage } from '../../stores/remoteConfigStore'
import { useLocale } from '../../i18n/LocaleProvider'
import './ChatListPage.css'

type RelationTab = 'all' | 'challenging' | 'girlfriend'

/** 웹 통화 라이브러리. 목록과 관계는 기존 conversations API가 원본이다. */
export default function ChatListPage() {
  const { t } = useLocale()
  const navigate = useNavigate()
  const applyStages = useStageStore((state) => state.apply)
  const stages = useStageStore((state) => state.stages)
  const girlfriendStage = useGirlfriendStage()
  const [rows, setRows] = useState<ConversationRow[]>([])
  const [isLoading, setIsLoading] = useState(true)
  const [loadError, setLoadError] = useState<string | null>(null)
  const [tab, setTab] = useState<RelationTab>('all')

  const load = useCallback(async () => {
    setIsLoading(true)
    try {
      const list = await conversationApi.list()
      setRows(list)
      const map: Record<string, number> = {}
      for (const row of list) map[String(row.character_id)] = row.stage
      applyStages(map)
      setLoadError(null)
    } catch (error) {
      setLoadError(error instanceof Error ? error.message : t('chat.listLoadFailed'))
    } finally {
      setIsLoading(false)
    }
  }, [applyStages, t])

  useEffect(() => { void load() }, [load])

  const girlfriendRows = useMemo(
    () => rows.filter((row) => stages[String(row.character_id)] === girlfriendStage),
    [rows, stages, girlfriendStage],
  )
  const challengingRows = useMemo(
    () => rows.filter((row) => stages[String(row.character_id)] !== girlfriendStage),
    [rows, stages, girlfriendStage],
  )
  const visibleRows = tab === 'all' ? rows : tab === 'girlfriend' ? girlfriendRows : challengingRows
  const filters: { id: RelationTab; label: string; count: number }[] = [
    { id: 'all', label: t('common.all'), count: rows.length },
    { id: 'challenging', label: t('stage.inProgress'), count: challengingRows.length },
    { id: 'girlfriend', label: t('common.girlfriend'), count: girlfriendRows.length },
  ]

  return (
    <div className="chat-list">
      <header className="call-hub__header">
        <div>
          <p className="call-hub__eyebrow">VIDEO CALLS</p>
          <h1>{t('nav.calls')}</h1>
          <p className="call-hub__description">{t('chat.hubDescription')}</p>
        </div>
        <button type="button" className="call-hub__explore" onClick={() => navigate('/explore')}>
          {t('common.meetCharacters')} <Icon name="arrow_forward" size={18} />
        </button>
      </header>

      <div className="call-hub__toolbar">
        <div className="call-hub__filters" role="group" aria-label={t('chat.filterAria')}>
          {filters.map((filter) => (
            <button key={filter.id} type="button" className={`call-hub__filter${tab === filter.id ? ' is-active' : ''}`} aria-pressed={tab === filter.id} onClick={() => setTab(filter.id)}>
              {filter.label}
              {filter.count > 0 && <span>{filter.count}</span>}
            </button>
          ))}
        </div>
        <button type="button" className="call-hub__refresh" aria-label={t('chat.refreshAria')} disabled={isLoading} onClick={() => void load()}>
          <Icon name="refresh" size={18} /><span>{t('common.refresh')}</span>
        </button>
      </div>

      <section className="call-hub__content" aria-label={t('chat.myContacts')} aria-busy={isLoading}>
        {loadError && (
          <div className="call-hub__error" role="alert">
            <Icon name="error_outline" size={20} />
            <span>{loadError}</span>
            <button type="button" disabled={isLoading} onClick={() => void load()}>{t('common.retry')}</button>
          </div>
        )}
        {isLoading && rows.length === 0 ? (
          <div className="call-hub__loading" role="status"><div className="spinner" /><span>{t('chat.contactsLoading')}</span></div>
        ) : visibleRows.length > 0 ? (
          <div className="call-hub__grid">
            {visibleRows.map((row) => (
              <CallContact
                key={row.character_id}
                row={row}
                stage={stages[String(row.character_id)] ?? row.stage}
                onProfile={() => navigate(`/characters/${row.character_id}`)}
                onHistory={() => navigate(`/chat/${row.character_id}`)}
                onCall={() => void openVideoCall(navigate, row.character_id)}
              />
            ))}
          </div>
        ) : !loadError && (
          <div className="call-hub__empty">
            <Icon name={tab === 'girlfriend' ? 'favorite' : 'videocam'} size={32} />
            <h2>{t(tab === 'girlfriend' ? 'chat.emptyGirlfriend' : tab === 'challenging' ? 'chat.emptyChallenging' : 'chat.emptyAll')}</h2>
            <p>{t('chat.emptyBody')}</p>
            <button type="button" onClick={() => navigate('/explore')}>{t('common.goExplore')} <Icon name="arrow_forward" size={18} /></button>
          </div>
        )}
      </section>
    </div>
  )
}

function CallContact({ row, stage, onProfile, onHistory, onCall }: {
  row: ConversationRow
  stage: number
  onProfile: () => void
  onHistory: () => void
  onCall: () => void
}) {
  const { locale, t } = useLocale()
  const girlfriendStage = useGirlfriendStage()
  const girlfriend = stage === girlfriendStage
  const name = row.character_name ?? ''
  return (
    <article className="call-contact">
      <button type="button" className="call-contact__portrait" aria-label={t('chat.contactProfileAria', { name })} onClick={onProfile}>
        {row.profile_photo_url ? <img src={row.profile_photo_url} alt="" loading="lazy" draggable={false} /> : <Icon name="person" size={48} />}
        <span className="call-contact__portrait-hint">{t('profile.view')} <Icon name="arrow_outward" size={17} /></span>
      </button>
      <div className="call-contact__meta">
        <span className={`call-contact__relationship${girlfriend ? ' is-girlfriend' : ''}`}>
          <span className="call-contact__relationship-dots" aria-hidden="true">
            {[1, 2, 3].map((step) => <i key={step} className={step <= stage ? 'is-on' : undefined} />)}
          </span>
          <strong>
            {girlfriend
              ? t('common.girlfriend')
              : t(stageShortLabel(stage > 0 ? stage : null, row.last_message_at !== null))}
          </strong>
        </span>
        {row.last_message_at && <time dateTime={row.last_message_at}>{conversationTimeLabel(row.last_message_at, locale)}</time>}
      </div>
      <button type="button" className="call-contact__name" onClick={onProfile}><h2>{name}</h2><Icon name="arrow_outward" size={18} /></button>
      {girlfriend && row.preview && <p className="call-contact__preview">{row.preview}</p>}
      <div className="call-contact__actions">
        <button type="button" className="call-contact__call" onClick={onCall}>
          <Icon name="videocam" size={19} />{t(girlfriend ? 'common.videoCall' : 'chat.continueChallenge')}<Icon name="arrow_forward" size={18} />
        </button>
        {girlfriend && <button type="button" className="call-contact__history" onClick={onHistory}>{t('chat.history')}</button>}
      </div>
    </article>
  )
}
