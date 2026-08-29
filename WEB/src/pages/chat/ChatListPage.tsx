import { useCallback, useEffect, useMemo, useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { Avatar } from '../../components/Avatar'
import { Icon } from '../../components/Icon'
import { SegmentedTabs } from '../../components/SegmentedTabs'
import { conversationApi } from '../../api/conversationApi'
import { openVideoCall } from '../../call/openVideoCall'
import type { ConversationRow } from '../../api/types'
import { GIRLFRIEND_STAGE, STAGE_NAMES } from '../../config/constants'
import { stageShortLabel } from '../../domain/callStage'
import { conversationTimeLabel } from '../../domain/dates'
import { useStageStore } from '../../stores/stageStore'
import './ChatListPage.css'

type RelationTab = 'girlfriend' | 'challenging'

/**
 * 통화(=대화) 목록. iOS `ChatListView` 대응.
 *
 * 여자친구와 도전 중은 성격이 다르다 — 여자친구는 대화 이력이 있고, 도전 중은
 * 텍스트 채팅이 잠겨 있어 이력이 아예 없다. 한 화면에 섞으면 절반이 빈 줄이 되므로
 * 세그먼트로 가르고, 도전 중 카드는 미리보기 대신 **지금 몇 단계인지**를 보여 준다.
 *
 * iOS 의 pull-to-refresh 는 헤더 새로고침 버튼으로 대신한다 — 브라우저에서 당겨서
 * 새로고침은 페이지 리로드와 겹친다.
 */
export default function ChatListPage() {
  const navigate = useNavigate()
  const applyStages = useStageStore((state) => state.apply)
  const stages = useStageStore((state) => state.stages)

  const [rows, setRows] = useState<ConversationRow[]>([])
  const [isLoading, setIsLoading] = useState(true)
  const [loadError, setLoadError] = useState<string | null>(null)
  const [tab, setTab] = useState<RelationTab>('girlfriend')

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
      setLoadError(error instanceof Error ? error.message : '대화 목록을 불러오지 못했어요')
    } finally {
      setIsLoading(false)
    }
  }, [applyStages])

  useEffect(() => {
    void load()
  }, [load])

  const girlfriendRows = useMemo(
    () => rows.filter((row) => stages[String(row.character_id)] === GIRLFRIEND_STAGE),
    [rows, stages],
  )
  const challengingRows = useMemo(
    () => rows.filter((row) => stages[String(row.character_id)] !== GIRLFRIEND_STAGE),
    [rows, stages],
  )

  return (
    <div className="chat-list">
      <div className="chat-list__head">
        {rows.length > 0 && (
          <SegmentedTabs<RelationTab>
            value={tab}
            onChange={setTab}
            items={[
              {
                id: 'girlfriend',
                label: '여자친구',
                icon: 'favorite',
                count: girlfriendRows.length,
                tint: 'var(--romance)',
              },
              {
                id: 'challenging',
                label: '도전 중',
                icon: 'local_fire_department',
                count: challengingRows.length,
                tint: 'var(--challenge)',
              },
            ]}
          />
        )}
        <button
          type="button"
          className="chat-list__refresh"
          aria-label="새로고침"
          onClick={() => void load()}
        >
          <Icon name="refresh" size={18} bold />
        </button>
      </div>

      {isLoading && rows.length === 0 && <div className="spinner spinner--page" />}

      {!isLoading && rows.length === 0 && (
        <div className="chat-list__empty">
          <Icon name="forum" size={30} />
          <p className="chat-list__empty-title">{loadError ?? '아직 대화한 캐릭터가 없어요'}</p>
          <p className="chat-list__empty-sub">탐색에서 마음에 드는 캐릭터와 먼저 이야기해보세요</p>
        </div>
      )}

      {rows.length > 0 && (
        <div className="chat-list__body">
          {tab === 'girlfriend' ? (
            girlfriendRows.length === 0 ? (
              <p className="chat-list__tab-empty">아직 여자친구가 된 상대가 없어요</p>
            ) : (
              girlfriendRows.map((row) => (
                <GirlfriendRow
                  key={row.character_id}
                  row={row}
                  onOpenRoom={() => navigate(`/chat/${row.character_id}`)}
                  onCall={() => void openVideoCall(navigate, row.character_id)}
                />
              ))
            )
          ) : challengingRows.length === 0 ? (
            <p className="chat-list__tab-empty">도전 중인 상대가 없어요</p>
          ) : (
            challengingRows.map((row) => (
              <ChallengeCard
                key={row.character_id}
                row={row}
                stage={stages[String(row.character_id)] ?? 0}
                onProfile={() => navigate(`/characters/${row.character_id}`)}
                onCall={() => void openVideoCall(navigate, row.character_id)}
              />
            ))
          )}
        </div>
      )}
    </div>
  )
}

/* --------------------------- 여자친구 줄 --------------------------- */

function GirlfriendRow({
  row,
  onOpenRoom,
  onCall,
}: {
  row: ConversationRow
  onOpenRoom: () => void
  onCall: () => void
}) {
  return (
    <article className="chat-card chat-card--gf">
      <button type="button" className="chat-card__head" onClick={onOpenRoom}>
        <Avatar url={row.profile_photo_url} name={row.character_name ?? ''} size={52} ring="romance" />
        <div className="chat-card__text">
          <div className="chat-card__title-line">
            <span className="chat-card__name truncate">{row.character_name ?? ''}</span>
            <span className="chat-card__time">{conversationTimeLabel(row.last_message_at)}</span>
          </div>
          <p className="chat-card__preview truncate">{row.preview ?? ''}</p>
        </div>
      </button>

      <div className="chat-card__actions">
        <button type="button" className="chat-card__ghost" onClick={onOpenRoom}>
          <Icon name="chat_bubble" size={12} filled bold />
          채팅하기
        </button>
        <button type="button" className="chat-card__call" onClick={onCall}>
          <Icon name="videocam" size={12} filled bold />
          영상통화
        </button>
      </div>
    </article>
  )
}

/* --------------------------- 도전 중 카드 --------------------------- */

function ChallengeCard({
  row,
  stage,
  onProfile,
  onCall,
}: {
  row: ConversationRow
  stage: number
  onProfile: () => void
  onCall: () => void
}) {
  return (
    <article className="chat-card chat-card--challenge">
      <div className="chat-card__head chat-card__head--static">
        <Avatar url={row.profile_photo_url} name={row.character_name ?? ''} size={52} />
        <div className="chat-card__text">
          <span className="chat-card__name truncate">{row.character_name ?? ''}</span>
          <div className="chat-card__stage">
            <span className="chat-card__dots">
              {STAGE_NAMES.map((name, index) => (
                <span key={name} className={index + 1 <= stage ? 'is-on' : ''} />
              ))}
            </span>
            <span className="chat-card__stage-label">
              {stageShortLabel(stage > 0 ? stage : null)}
            </span>
          </div>
        </div>
      </div>

      <div className="chat-card__actions">
        <button type="button" className="chat-card__ghost" onClick={onProfile}>
          프로필 보기
        </button>
        <button type="button" className="chat-card__call" onClick={onCall}>
          <Icon name="videocam" size={12} filled bold />
          통화 도전
        </button>
      </div>
    </article>
  )
}
