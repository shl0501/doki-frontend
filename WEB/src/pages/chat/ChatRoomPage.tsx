import { useCallback, useEffect, useRef, useState } from 'react'
import { useNavigate, useParams } from 'react-router-dom'
import { Avatar } from '../../components/Avatar'
import { Icon } from '../../components/Icon'
import { ReportSheet } from '../../components/ReportSheet'
import { useLongPress } from '../../hooks/useLongPress'
import { useDragScroll } from '../../hooks/useDragScroll'
import { useSafeBack } from '../../hooks/useSafeBack'
import { characterApi } from '../../api/characterApi'
import { conversationApi } from '../../api/conversationApi'
import { openVideoCall } from '../../call/openVideoCall'
import type { ChatPhoto } from '../../api/types'
import { ApiError } from '../../api/client'
import { CHAT_LOCKED_TOAST } from '../../config/constants'
import { chatRoomAccess } from '../../domain/chatAccess'
import { classifyProfileFailure } from '../../domain/profileAccess'
import { parseCharacterId } from '../../domain/routeParams'
import { appOnlyPreregisterPath } from '../../domain/appOnlyFeature'
import {
  DAILY_FREE_UNLOCK_LIMIT_MESSAGE,
  TEXT_CHAT_DISABLED_MESSAGE,
  isFreeUnlock,
  webLimitOf,
} from '../../domain/webDailyLimit'
import { useAuthStore } from '../../stores/authStore'
import { useStageStore } from '../../stores/stageStore'
import { remoteConfig } from '../../stores/remoteConfigStore'
import { showToast } from '../../stores/toastStore'
import { useLocale } from '../../i18n/LocaleProvider'
import './ChatRoomPage.css'

/** 말풍선 한 줄. iOS `ChatMessage` 대응. */
interface Bubble {
  id: number
  fromMe: boolean
  text: string
  kind: 'normal' | 'divider' | 'call' | 'photo'
  photo?: ChatPhoto | null
}

/**
 * 대화 기록. iOS `ChatRoomView` 에서 왔지만 웹은 **읽기 전용**이다.
 *
 * 웹은 영상통화 밖의 텍스트 채팅을 열지 않는다(2026-10-07, 서버도 403 TEXT_CHAT_DISABLED 로
 * 막는다 — 여자친구여도). 그래서 입력창·첫 마디(opening)·추천 답변을 걷고, 그 자리에 "대화는
 * 영상통화에서" 안내와 통화 버튼을 둔다. 통화 안의 입력(VideoCallPage)은 그대로다.
 *
 * **잠긴 사진**은 블러 + 자물쇠로 가린다. 웹은 사진을 무료(가격 0)로 주므로, 무료면 눌러서
 * 해금 API 를 부르고 원본으로 바꾼다. 하루 무료 횟수를 넘기면(429) 내일을 안내한다.
 * 유료 가격이 붙은 사진은 예전처럼 표시만 한다.
 */
export default function ChatRoomPage() {
  const { t } = useLocale()
  const { characterId = '' } = useParams()
  const navigate = useNavigate()
  const safeBack = useSafeBack('/chat')
  const numericId = parseCharacterId(characterId)
  /** 프로필 응답으로 진입을 먼저 판단한다. 'allowed' 전에는 이력·첫 인사를 부르지 않는다. */
  // 판단 결과를 방 id와 묶어 둔다. 방이 바뀐 첫 렌더에서 이전 방의 'allowed'가 새 방에 새지 않는다.
  const [accessResult, setAccessResult] = useState<{ id: number; status: 'allowed' | 'error' } | null>(null)
  const access: 'checking' | 'allowed' | 'error' =
    accessResult !== null && accessResult.id === numericId ? accessResult.status : 'checking'
  const [profileAttempt, setProfileAttempt] = useState(0)

  const [messages, setMessages] = useState<Bubble[]>([])
  /** 지금 해금 요청 중인 사진(photo_id). 두 번 눌러도 한 번만 보낸다. */
  const [unlockingPhotoId, setUnlockingPhotoId] = useState<number | null>(null)
  const [name, setName] = useState('')
  const [photoUrl, setPhotoUrl] = useState<string | null>(null)
  const [showMenu, setShowMenu] = useState(false)
  /** 길게 눌러 신고할 캐릭터 말풍선(App Store 1.2 — AI 발화 신고). */
  const [reportingBubble, setReportingBubble] = useState<Bubble | null>(null)

  const nextId = useRef(1)
  const bottom = useRef<HTMLDivElement | null>(null)
  const messagesDrag = useDragScroll<HTMLDivElement>('y')

  /* ------------------------------ 로드 ------------------------------ */

  useEffect(() => {
    if (numericId === null) {
      navigate('/explore', { replace: true })
      return
    }
    const controller = new AbortController()
    const decide = (stage: number | undefined) =>
      chatRoomAccess(stage, useStageStore.getState().stages[numericId] ?? null, remoteConfig.girlfriendStage())
    void characterApi
      .profile(numericId, controller.signal)
      .then(async (detail) => {
        let decision = decide(detail.stage)
        // 프로필은 optional 인증이라 만료된 토큰이면 서버가 익명(단계 0)으로 답한다. 직접 진입하면
        // 단계 캐시도 아직 비어 있다. 회원이면 required 목록으로 토큰을 갱신하고 캐시를 채운 뒤 다시 본다.
        if (decision === 'locked' && useAuthStore.getState().status === 'member') {
          await useStageStore.getState().refresh()
          if (controller.signal.aborted) return
          decision = decide(detail.stage)
        }
        if (decision === 'locked') {
          showToast(t(CHAT_LOCKED_TOAST), 'lock')
          navigate(`/characters/${numericId}`, { replace: true })
          return
        }
        setName(detail.name ?? '')
        setPhotoUrl(detail.profile_photo_url)
        setAccessResult({ id: numericId, status: 'allowed' })
      })
      .catch((error: unknown) => {
        if (controller.signal.aborted) return
        // 404·성인/본인인증 403 은 재시도로 풀리지 않는다 — 프로필 화면이 이유를 설명한다.
        if (error instanceof ApiError && classifyProfileFailure(error.status, error.code) !== 'error') {
          navigate(`/characters/${numericId}`, { replace: true })
          return
        }
        setAccessResult({ id: numericId, status: 'error' })
      })
    return () => controller.abort()
    // 진입 판단은 방(numericId)과 재시도 때만 한다. 번역·navigate 가 바뀌어도 다시 묻지 않는다.
    // 단계 캐시는 응답 시점에 getState()로 읽는다.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [numericId, profileAttempt])

  useEffect(() => {
    if (numericId === null || access !== 'allowed') return
    const controller = new AbortController()
    void conversationApi
      .messages(numericId, 30, controller.signal)
      .then((history) => {
        const mapped: Bubble[] = []
        for (const row of history) {
          // 사진 행은 content 가 제목뿐이라, 텍스트 말풍선이 아니라 사진으로 그린다.
          if (row.photo) {
            mapped.push({
              id: nextId.current++,
              fromMe: false,
              text: row.photo.title ?? '',
              kind: 'photo',
              photo: row.photo,
            })
            continue
          }
          if (!row.content || row.content.length === 0) continue
          // iOS 는 통화 중 메시지(call_id 있음)도 일반 말풍선으로 그린다 — 그대로 따른다.
          mapped.push({
            id: nextId.current++,
            fromMe: row.role === 'member' || row.role === 'user',
            text: row.content,
            kind: 'normal',
          })
        }
        setMessages(mapped)
      })
      .catch(() => {
        // 이력이 없거나 인증 실패 — 빈 방으로 둔다.
      })
    return () => controller.abort()
  }, [numericId, access])

  // 기록을 받으면 마지막 대화로. iOS 의 scrollTo(last) 재현.
  useEffect(() => {
    bottom.current?.scrollIntoView({ behavior: 'smooth', block: 'end' })
  }, [messages.length])

  /* --------------------------- 사진 해금 --------------------------- */

  /**
   * 잠긴 사진을 연다 — 화면이 본 가격(웹은 0)을 그대로 싣는다. 열리면 그 말풍선만 원본으로 바꾼다.
   */
  const unlockPhoto = useCallback(
    async (photo: ChatPhoto) => {
      if (numericId === null || unlockingPhotoId !== null || !isFreeUnlock(photo.unlock_cost)) return
      setUnlockingPhotoId(photo.photo_id)
      try {
        const result = await characterApi.unlockPhoto(numericId, photo.photo_id, 0, crypto.randomUUID())
        setMessages((current) =>
          current.map((bubble) =>
            bubble.photo?.photo_id === photo.photo_id
              ? { ...bubble, photo: { ...bubble.photo, url: result.url ?? bubble.photo.url, locked: false } }
              : bubble,
          ),
        )
      } catch (error) {
        const limit = webLimitOf(error)
        if (limit?.kind === 'freeUnlock') showToast(t(DAILY_FREE_UNLOCK_LIMIT_MESSAGE), 'lock')
        else showToast(t('chat.photoOpenFailed'), 'error')
      } finally {
        setUnlockingPhotoId(null)
      }
    },
    [numericId, t, unlockingPhotoId],
  )

  return (
    <div className="chat-room" onClick={() => setShowMenu(false)}>
      <header className="chat-room__header">
        <button type="button" className="chat-room__back" aria-label={t('common.back')} onClick={safeBack}>
          <Icon name="chevron_left" size={20} bold />
        </button>
        <Avatar url={photoUrl} name={name} size={36} />
        <span className="chat-room__name truncate">{name}</span>
        <div className="spacer" />
        <button
          type="button"
          className="chat-room__call"
          onClick={() => void openVideoCall(navigate, characterId)}
        >
          <Icon name="videocam" size={13} filled bold />
          {t('common.videoCall')}
        </button>
        <button
          type="button"
          className="chat-room__more"
          aria-label={t('common.more')}
          onClick={(event) => {
            event.stopPropagation()
            setShowMenu((value) => !value)
          }}
        >
          <Icon name="more_horiz" size={16} bold />
        </button>
        {showMenu && (
          <div className="chat-room__menu">
            {([
              ['pin', t('chat.menu.pin')],
              ['notifications', t('chat.menu.notifications')],
              ['leave', t('chat.menu.leave')],
            ] as const).map(([id, label]) => (
              <button
                key={id}
                type="button"
                className={id === 'leave' ? 'is-destructive' : ''}
                onClick={() => setShowMenu(false)}
              >
                {label}
              </button>
            ))}
          </div>
        )}
      </header>

      {access === 'error' && (
        <div className="chat-room__load-error" role="alert">
          <span>{t('profile.loadFailed')}</span>
          <button type="button" onClick={() => setProfileAttempt((value) => value + 1)}>
            {t('common.retry')}
          </button>
        </div>
      )}

      <div className="chat-room__scroll" {...messagesDrag}>
        <div className="chat-room__messages">
          {messages.map((message) =>
            message.kind === 'divider' ? (
              <CallDivider key={message.id} text={message.text} />
            ) : message.kind === 'photo' ? (
              <PhotoBubble
                key={message.id}
                message={message}
                name={name}
                photoUrl={photoUrl}
                unlocking={message.photo != null && unlockingPhotoId === message.photo.photo_id}
                onUnlock={(photo) => void unlockPhoto(photo)}
              />
            ) : (
              <TextBubble
                key={message.id}
                message={message}
                name={name}
                photoUrl={photoUrl}
                onReport={message.fromMe ? undefined : () => setReportingBubble(message)}
              />
            ),
          )}
          <div ref={bottom} />
        </div>
      </div>

      {/* 웹은 영상통화 밖에서 텍스트 채팅을 하지 않는다 — 입력창 대신 통화로 안내한다. */}
      <div className="chat-room__composer chat-room__call-only" role="note">
        <span className="chat-room__call-only-text">
          <Icon name="videocam" size={16} filled />
          {t(TEXT_CHAT_DISABLED_MESSAGE)}
        </span>
        <button
          type="button"
          className="chat-room__call-only-cta pressable"
          disabled={numericId === null}
          onClick={() => void openVideoCall(navigate, characterId)}
        >
          {t('chat.startVideoCall')}
        </button>
        {/* 텍스트 채팅은 앱 전용이다 — 앱 사전신청으로. */}
        <button
          type="button"
          className="chat-room__call-only-app"
          onClick={() => navigate(appOnlyPreregisterPath('chat'))}
        >
          {t('chat.appOnlyCta')}
          <Icon name="arrow_forward" size={14} />
        </button>
      </div>

      {/* 대화 메시지 신고 — 이력이 지워져도 검토할 수 있게 원문(snapshot)을 같이 보낸다. */}
      <ReportSheet
        open={reportingBubble !== null}
        target="message"
        targetId={reportingBubble?.id ?? 0}
        snapshot={reportingBubble?.text}
        onClose={() => setReportingBubble(null)}
      />
    </div>
  )
}

/* ----------------------------- 말풍선 ----------------------------- */

function TextBubble({
  message,
  name,
  photoUrl,
  onReport,
}: {
  message: Bubble
  name: string
  photoUrl: string | null
  /** 캐릭터 말풍선만 — 길게 누르면 신고 시트(iOS contextMenu). */
  onReport?: () => void
}) {
  const { t } = useLocale()
  const isCall = message.kind === 'call'
  const longPress = useLongPress(() => onReport?.())
  return (
    <div className={`bubble-row${message.fromMe ? ' is-mine' : ''}`}>
      {!message.fromMe && <Avatar url={photoUrl} name={name} size={32} />}
      <div className="bubble-col">
        {isCall && (
          <span className="bubble__call-tag">
            <Icon name="videocam" size={9} filled bold />
            {t('common.videoCall')}
          </span>
        )}
        <div
          className={`bubble${message.fromMe ? ' bubble--mine' : ''}${isCall ? ' bubble--call' : ''}`}
          {...(onReport ? longPress : {})}
        >
          {message.text}
        </div>
      </div>
    </div>
  )
}

/**
 * 캐릭터가 보낸 사진.
 *
 * 잠긴 사진은 블러 + 자물쇠로 가린다. 무료(웹, 가격 0)면 자물쇠 자리가 "무료로 보기" 버튼이 되고,
 * 누르면 해금 API 로 원본을 받는다. 유료 가격이 붙은 사진은 가격만 보여 준다.
 */
function PhotoBubble({
  message,
  name,
  photoUrl,
  unlocking,
  onUnlock,
}: {
  message: Bubble
  name: string
  photoUrl: string | null
  unlocking: boolean
  onUnlock: (photo: ChatPhoto) => void
}) {
  const { t } = useLocale()
  const photo = message.photo ?? null
  const locked = photo?.locked ?? false
  const cost = photo?.unlock_cost
  const free = locked && isFreeUnlock(cost)
  // 잠긴 사진에는 서버가 흐리게 만든 사본만 깐다. 잠긴 동안에는 url 이 실려 와도 쓰지 않는다.
  const shown = (locked ? photo?.preview_url : photo?.url) ?? null

  return (
    <div className="bubble-row">
      <Avatar url={photoUrl} name={name} size={32} />
      <div className="bubble-col">
        <div className="photo-bubble">
          {shown ? (
            <img src={shown} alt={locked ? t('chat.lockedPhoto') : (photo?.title ?? '')} />
          ) : (
            <div className="photo-bubble__blank" />
          )}
          {locked && free && photo && (
            <button
              type="button"
              className="photo-bubble__lock photo-bubble__unlock"
              disabled={unlocking}
              onClick={() => onUnlock(photo)}
            >
              {unlocking ? <div className="spinner" /> : <Icon name="lock_open" size={20} filled bold />}
              <span>{t('paid.viewFree')}</span>
            </button>
          )}
          {locked && !free && (
            <div className="photo-bubble__lock">
              <Icon name="lock" size={20} filled bold />
              {cost !== null && cost !== undefined && <span>{t('paid.viewForCredits', { n: cost })}</span>}
            </div>
          )}
        </div>
        {photo?.title && !locked && (
          <span className="photo-bubble__title">{photo.title}</span>
        )}
      </div>
    </div>
  )
}

/** `─── 23:45 통화 종료 ───` (DESIGN.md 2.5) */
function CallDivider({ text }: { text: string }) {
  return (
    <div className="call-divider">
      <span className="call-divider__line" />
      <span className="call-divider__label">
        <Icon name="call" size={9} filled bold />
        {text}
      </span>
      <span className="call-divider__line" />
    </div>
  )
}
