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
      setLoadError(error instanceof Error ? error.message : t('통화 목록을 불러오지 못했어요'))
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
    { id: 'all', label: t('전체'), count: rows.length },
    { id: 'challenging', label: t('도전 중'), count: challengingRows.length },
    { id: 'girlfriend', label: t('여자친구'), count: girlfriendRows.length },
  ]

  return (
    <div className="chat-list">
      <header className="call-hub__header">
        <div>
          <p className="call-hub__eyebrow">VIDEO CALLS</p>
          <h1>{t('통화')}</h1>
          <p className="call-hub__description">{t('멈춰둔 이야기, 다시 얼굴을 마주하고 이어가세요.')}</p>
        </div>
        <button type="button" className="call-hub__explore" onClick={() => navigate('/explore')}>
          {t('캐릭터 만나기')} <Icon name="arrow_forward" size={18} />
        </button>
      </header>

      <div className="call-hub__toolbar">
        <div className="call-hub__filters" role="group" aria-label={t('통화 상대 필터')}>
          {filters.map((filter) => (
            <button key={filter.id} type="button" className={`call-hub__filter${tab === filter.id ? ' is-active' : ''}`} aria-pressed={tab === filter.id} onClick={() => setTab(filter.id)}>
              {filter.label}
              {filter.count > 0 && <span>{filter.count}</span>}
            </button>
          ))}
        </div>
        <button type="button" className="call-hub__refresh" aria-label={t('통화 목록 새로고침')} disabled={isLoading} onClick={() => void load()}>
          <Icon name="refresh" size={18} /><span>{t('새로고침')}</span>
        </button>
      </div>

      <section className="call-hub__content" aria-label={t('나의 통화 상대')} aria-busy={isLoading}>
        {loadError && (
          <div className="call-hub__error" role="alert">
            <Icon name="error_outline" size={20} />
            <span>{loadError}</span>
            <button type="button" disabled={isLoading} onClick={() => void load()}>{t('다시 시도')}</button>
          </div>
        )}
        {isLoading && rows.length === 0 ? (
          <div className="call-hub__loading" role="status"><div className="spinner" /><span>{t('통화 상대를 불러오는 중이에요')}</span></div>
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
            <h2>{t(tab === 'girlfriend' ? '아직 여자친구가 된 상대가 없어요' : tab === 'challenging' ? '도전 중인 이야기가 없어요' : '첫 통화를 시작해볼까요?')}</h2>
            <p>{t('마음에 드는 캐릭터를 고르고, 통화로 조금씩 가까워져 보세요.')}</p>
            <button type="button" onClick={() => navigate('/explore')}>{t('탐색으로 가기')} <Icon name="arrow_forward" size={18} /></button>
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
      <button type="button" className="call-contact__portrait" aria-label={locale === 'ko-KR' ? `${name} 프로필 보기` : locale === 'ja-JP' ? `${name}のプロフィールを見る` : locale === 'hi-IN' ? `${name} की प्रोफ़ाइल देखें` : locale === 'es-ES' ? `Ver el perfil de ${name}` : `View ${name}'s profile`} onClick={onProfile}>
        {row.profile_photo_url ? <img src={row.profile_photo_url} alt="" loading="lazy" draggable={false} /> : <Icon name="person" size={48} />}
        <span className="call-contact__portrait-hint">{t('프로필 보기')} <Icon name="arrow_outward" size={17} /></span>
      </button>
      <div className="call-contact__meta">
        <span className={`call-contact__relationship${girlfriend ? ' is-girlfriend' : ''}`}>
          <span className="call-contact__relationship-dots" aria-hidden="true">
            {[1, 2, 3].map((step) => <i key={step} className={step <= stage ? 'is-on' : undefined} />)}
          </span>
          <strong>
            {girlfriend
              ? t('여자친구')
              : t(stageShortLabel(stage > 0 ? stage : null, row.last_message_at !== null))}
          </strong>
        </span>
        {row.last_message_at && <time dateTime={row.last_message_at}>{conversationTimeLabel(row.last_message_at, locale)}</time>}
      </div>
      <button type="button" className="call-contact__name" onClick={onProfile}><h2>{name}</h2><Icon name="arrow_outward" size={18} /></button>
      {girlfriend && row.preview && <p className="call-contact__preview">{row.preview}</p>}
      <div className="call-contact__actions">
        <button type="button" className="call-contact__call" onClick={onCall}>
          <Icon name="videocam" size={19} />{t(girlfriend ? '영상통화' : '이어서 도전하기')}<Icon name="arrow_forward" size={18} />
        </button>
        {girlfriend && <button type="button" className="call-contact__history" onClick={onHistory}>{t('대화 기록')}</button>}
      </div>
    </article>
  )
}
