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
import { StreamError } from '../../api/conversationStreamApi'
import { runConversationTurn } from '../../api/conversationTurnStream'
import { useReplySuggestions } from '../../hooks/useReplySuggestions'
import { openVideoCall } from '../../call/openVideoCall'
import type { ConversationTurnEffect } from '../../domain/conversationTurnState'
import { DialogueGeneration, sentencesIn } from '../../domain/dialogueSentenceBuffer'
import { DialogueSubtitleTurn } from '../../domain/dialogueSubtitleTurn'
import type { ChatPhoto } from '../../api/types'
import { ApiError } from '../../api/client'
import { CHAT_LOCKED_TOAST, LOCKED_PHOTO_BLUR_PX } from '../../config/constants'
import { chatRoomAccess } from '../../domain/chatAccess'
import { classifyProfileFailure } from '../../domain/profileAccess'
import { parseCharacterId } from '../../domain/routeParams'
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
 * 채팅방. iOS `ChatRoomView` 대응.
 *
 * **잠긴 사진은 표시만 가린다**(블러 22px + 자물쇠 + 비용 pill). 해금 API 를 부르지
 * 않는 것은 iOS 와 같은 상태다 — 서버가 blurred 본을 따로 내려주면 그때 블러를 걷는다.
 * 원본 URL 이 그대로 오므로 이 가림은 보호가 아니라 표시라는 점을 분명히 해 둔다.
 *
 * 답변은 세그먼트로 쪼개져 온다(ADR-0009) — 말풍선도 그대로 나눠 붙인다.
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

  /**
   * 확정 응답 뒤의 추천 답변 — 버튼은 입력창 바로 위에 붙고, 선택은 **입력창을 채우기만** 한다.
   * 추천은 대화의 곁가지라 실패해도 화면 오류를 만들지 않는다(401 은 기존 인증 흐름 몫).
   */
  const { items: suggestionItems, begin: beginReplySuggestions, hide: hideReplySuggestions } =
    useReplySuggestions(characterId)

  const [messages, setMessages] = useState<Bubble[]>([])
  const [input, setInput] = useState('')
  const [isSending, setIsSending] = useState(false)
  /** 아직 확정되지 않은 초안 꼬리. 흐린 점선 말풍선으로 그린다. */
  const [draft, setDraft] = useState<string | null>(null)
  const [errorMessage, setErrorMessage] = useState<string | null>(null)
  const [name, setName] = useState('')
  const [photoUrl, setPhotoUrl] = useState<string | null>(null)
  const [showMenu, setShowMenu] = useState(false)
  /** 길게 눌러 신고할 캐릭터 말풍선(App Store 1.2 — AI 발화 신고). */
  const [reportingBubble, setReportingBubble] = useState<Bubble | null>(null)

  const nextId = useRef(1)
  const bottom = useRef<HTMLDivElement | null>(null)
  const messagesDrag = useDragScroll<HTMLDivElement>('y')
  /** 스트림이 도중에 끊겨도 이미 붙은 말풍선은 서버에 저장돼 있다 — 재전송 판단용. */
  const hasStreamedReply = useRef(false)
  /** 이번 턴에 초안으로 붙인 말풍선을 **메시지 ID로** 추적한다(iOS DialogueSubtitleTurn). */
  const subtitleTurn = useRef(new DialogueSubtitleTurn())
  /** 정본 정합이 끝날 때까지 다음 전송을 막는다(iOS commitPresentationTask). */
  const [isPresenting, setIsPresenting] = useState(false)
  /** 오프닝(캐릭터가 먼저 거는 첫 마디)의 세대. 사용자가 먼저 보내면 늦게 온 오프닝 효과를 버린다. */
  const openingGeneration = useRef(new DialogueGeneration())
  const openingAbort = useRef<AbortController | null>(null)
  const historyLoaded = useRef(false)
  const messagesRef = useRef<Bubble[]>([])
  useEffect(() => {
    messagesRef.current = messages
  }, [messages])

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
        messagesRef.current = mapped
      })
      .catch(() => {
        // 이력이 없거나 인증 실패 — 빈 방으로 둔다(전송은 그대로 동작).
      })
      .finally(() => {
        if (!controller.signal.aborted) historyLoaded.current = true
      })
    return () => controller.abort()
  }, [numericId, access])

  // 전송 후·수신 후·초안이 자라는 동안 항상 끝으로. iOS 의 scrollTo(last/draftAnchor) 재현.
  useEffect(() => {
    bottom.current?.scrollIntoView({ behavior: 'smooth', block: 'end' })
  }, [messages.length, draft])

  /* ------------------------------ 전송 ------------------------------ */

  /** 말풍선을 붙이고 그 ID 를 돌려준다(초안 추적용). */
  const append = useCallback((bubble: Omit<Bubble, 'id'>): number => {
    const id = nextId.current++
    const next = [...messagesRef.current, { ...bubble, id }]
    messagesRef.current = next
    setMessages(next)
    return id
  }, [])

  const removeByIds = useCallback((ids: number[]) => {
    if (ids.length === 0) return
    const set = new Set(ids)
    const next = messagesRef.current.filter((bubble) => !set.has(bubble.id))
    messagesRef.current = next
    setMessages(next)
  }, [])

  const canSend = access === 'allowed' && input.trim().length > 0 && !isSending && !isPresenting

  /**
   * 스트림 효과 하나를 화면에 적용한다 — iOS `applyTurnEffect`(ChatRoomView).
   *
   * **말풍선은 `draft_delta` 를 보고 붙인다.** `sentence` 는 생성이 끝난 뒤에야 한꺼번에 오는데
   * (실측 7문장이 10ms 안에), 그걸 기다리면 화면에는 통째로 튀어나온다. 문장 경계는
   * `DialogueSentenceBuffer` 규칙(종결부호 **뒤 공백**이 확인됐을 때만)이라 `3.14` 나 `?!` 를 잘못
   * 자르지 않는다. `output_ready` 는 대조용 — 세그먼트를 문장 경계로 믿지 않고 합쳐서 다시 나눈 뒤,
   * 초안으로 그린 것과 다르면 **추적 중인 ID만** 바로잡는다.
   */
  const applyTurnEffect = useCallback(
    (effect: ConversationTurnEffect) => {
      switch (effect.type) {
        case 'appendDraft': {
          for (const sentence of subtitleTurn.current.append(effect.delta)) {
            const id = append({ fromMe: false, text: sentence, kind: 'normal' })
            subtitleTurn.current.recordDisplayed(id, sentence)
            hasStreamedReply.current = true
          }
          // 아직 문장이 안 된 꼬리는 흐린 초안으로 바로 보여 준다.
          const tail = subtitleTurn.current.current
          setDraft(tail.length > 0 ? tail : null)
          return
        }
        case 'clearDraft':
          // 초안이 무효가 됐다. 이번 턴에 그린 말풍선만 걷어내고 다시 받는다.
          removeByIds(subtitleTurn.current.cancel())
          setDraft(null)
          hasStreamedReply.current = false
          return
        case 'commit': {
          setDraft(null)
          setIsPresenting(true)
          for (const sentence of subtitleTurn.current.finish()) {
            const id = append({ fromMe: false, text: sentence, kind: 'normal' })
            subtitleTurn.current.recordDisplayed(id, sentence)
          }
          const committed = sentencesIn(effect.segments)
          const reconciliation = subtitleTurn.current.reconciliation(committed)
          removeByIds(reconciliation.removeIDs)
          for (const text of reconciliation.appendTexts) append({ fromMe: false, text, kind: 'normal' })
          subtitleTurn.current.complete()
          hasStreamedReply.current = committed.length > 0 || hasStreamedReply.current
          setIsPresenting(false)
          return
        }
        default:
          return
      }
    },
    [append, removeByIds],
  )

  /** SSE 로 답변을 받는다 — 재시도·재수신·검증은 러너가 한다. */
  const streamReply = useCallback(
    async (message: string) => {
      const generation = openingGeneration.current.token
      hasStreamedReply.current = false
      setDraft(null)
      removeByIds(subtitleTurn.current.cancel())
      const { turnId } = await runConversationTurn(
        { kind: 'message', characterRef: characterId, message, clientMessageId: crypto.randomUUID() },
        applyTurnEffect,
      )
      // 확정(output_ready → commit)된 캐릭터 턴 하나에만 청한다. draft 단계에서는 부르지 않는다.
      if (openingGeneration.current.accepts(generation)) beginReplySuggestions(turnId)
    },
    [applyTurnEffect, beginReplySuggestions, characterId, removeByIds],
  )

  /**
   * 캐릭터가 먼저 말을 건다(turn 0) — iOS `ChatRoomView.loadOpeningIfNeeded`.
   * 이력이 비어 있을 때만. 실패(404·이미 시작된 run)는 화면에 띄우지 않고 초안만 걷는다.
   * 사용자가 먼저 전송하거나 방을 나가면 세대가 바뀌어 늦게 온 효과를 버린다.
   */
  const startOpening = useCallback(async () => {
    if (messagesRef.current.length > 0 || isSending) return
    const generation = openingGeneration.current.token
    const controller = new AbortController()
    openingAbort.current = controller
    try {
      const { turnId } = await runConversationTurn(
        { kind: 'opening', characterRef: characterId, signal: controller.signal },
        (effect) => {
          if (!openingGeneration.current.accepts(generation)) return
          applyTurnEffect(effect)
        },
      )
      // 첫 마디도 하나의 확정 턴이다 — 같은 계약으로 청한다.
      if (openingGeneration.current.accepts(generation)) beginReplySuggestions(turnId)
    } catch {
      if (openingGeneration.current.accepts(generation)) {
        removeByIds(subtitleTurn.current.cancel())
        setDraft(null)
      }
    } finally {
      if (openingAbort.current === controller) openingAbort.current = null
    }
  }, [applyTurnEffect, beginReplySuggestions, characterId, isSending, removeByIds])

  const invalidateOpening = useCallback(() => {
    openingGeneration.current.invalidate()
    openingAbort.current?.abort()
    openingAbort.current = null
  }, [])

  // 이력을 받은 뒤 빈 방이면 첫 마디를 청한다. 방을 나가면 무효화한다.
  useEffect(() => {
    if (numericId === null || access !== 'allowed') return
    let cancelled = false
    const timer = window.setInterval(() => {
      if (cancelled || !historyLoaded.current) return
      window.clearInterval(timer)
      void startOpening()
    }, 100)
    return () => {
      cancelled = true
      window.clearInterval(timer)
      invalidateOpening()
      hideReplySuggestions()
      historyLoaded.current = false
    }
    // 방(numericId)이 바뀌거나 진입이 허용될 때 한 번만 건다.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [numericId, access])

  /** 기존 방식. 답변이 다 만들어질 때까지 기다렸다가 한 번에 받는다. */
  const sendWithoutStreaming = useCallback(
    async (message: string) => {
      if (numericId === null) return
      try {
        const response = await conversationApi.send(numericId, message)
        // 답변은 세그먼트로 오지만 문장 경계로 믿지 않는다 — 합쳐서 말풍선 기준으로 다시 나눈다.
        for (const text of sentencesIn((response.replies ?? []).map((item) => item.reply))) {
          append({ fromMe: false, text, kind: 'normal' })
        }
        // 사진은 말풍선 뒤에 붙는다. 없는 턴이 대부분이다.
        if (response.photo) {
          append({
            fromMe: false,
            text: response.photo.title ?? '',
            kind: 'photo',
            photo: response.photo,
          })
        }
      } catch (error) {
        setErrorMessage(error instanceof Error ? error.message : t('메시지 전송에 실패했습니다.'))
      }
    },
    [append, numericId, t],
  )

  const send = useCallback(async () => {
    const trimmed = input.trim()
    if (trimmed.length === 0 || isSending || isPresenting || access !== 'allowed') return

    // 늦게 온 오프닝이 새 사용자 턴의 초안을 뒤늦게 초기화하지 않게.
    invalidateOpening()
    // 보내는 순간 추천은 무효다 — 답변 수신·commit 을 기다리지 않는다.
    hideReplySuggestions()
    append({ fromMe: true, text: trimmed, kind: 'normal' })
    setInput('')
    setIsSending(true)
    try {
      // 스트리밍을 먼저 시도한다. 이 캐릭터가 chat-svc 위임 대상이 아니거나
      // 서버가 스트림을 꺼 뒀으면 기존 방식으로 내려간다.
      try {
        await streamReply(trimmed)
        return
      } catch (error) {
        setDraft(null)
        if (error instanceof StreamError && error.shouldFallBack) {
          // 폴백 진행
        } else if (hasStreamedReply.current) {
          // 스트림이 도중에 끊겼다. 이미 붙은 말풍선은 서버에도 저장돼 있으므로
          // 다시 보내지 않는다 — 같은 말을 두 번 하게 된다.
          return
        }
      }
      await sendWithoutStreaming(trimmed)
    } finally {
      setIsSending(false)
      setDraft(null)
    }
  }, [
    access,
    append,
    hideReplySuggestions,
    input,
    invalidateOpening,
    isPresenting,
    isSending,
    sendWithoutStreaming,
    streamReply,
  ])

  return (
    <div className="chat-room" onClick={() => setShowMenu(false)}>
      <header className="chat-room__header">
        <button type="button" className="chat-room__back" aria-label={t('뒤로')} onClick={safeBack}>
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
          {t('영상통화')}
        </button>
        <button
          type="button"
          className="chat-room__more"
          aria-label={t('더보기')}
          onClick={(event) => {
            event.stopPropagation()
            setShowMenu((value) => !value)
          }}
        >
          <Icon name="more_horiz" size={16} bold />
        </button>
        {showMenu && (
          <div className="chat-room__menu">
            {['핀 고정하기', '알림 설정하기', '채팅방 나가기'].map((item) => (
              <button
                key={item}
                type="button"
                className={item === '채팅방 나가기' ? 'is-destructive' : ''}
                onClick={() => setShowMenu(false)}
              >
                {t(item)}
              </button>
            ))}
          </div>
        )}
      </header>

      {access === 'error' && (
        <div className="chat-room__load-error" role="alert">
          <span>{t('프로필을 불러오지 못했어요')}</span>
          <button type="button" onClick={() => setProfileAttempt((value) => value + 1)}>
            {t('다시 시도')}
          </button>
        </div>
      )}

      <div className="chat-room__scroll" {...messagesDrag}>
        <div className="chat-room__messages">
          {messages.map((message) =>
            message.kind === 'divider' ? (
              <CallDivider key={message.id} text={message.text} />
            ) : message.kind === 'photo' ? (
              <PhotoBubble key={message.id} message={message} name={name} photoUrl={photoUrl} />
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
          {draft && draft.length > 0 && (
            <div className="bubble-row">
              <Avatar url={photoUrl} name={name} size={32} />
              <div className="bubble bubble--draft">{draft}</div>
            </div>
          )}
          <div ref={bottom} />
        </div>
      </div>

      {/* 추천 답변(최대 3). 누르면 입력창만 채운다 — 자동 전송도, 점수·메시지 API 호출도 없다. */}
      <div className="chat-room__suggestions" aria-hidden={suggestionItems.length === 0}>
        {suggestionItems.map((suggestion) => (
          <button key={suggestion.id} type="button" onClick={() => setInput(suggestion.text)}>
            {suggestion.text}
          </button>
        ))}
      </div>

      <div className="chat-room__composer">
        <textarea
          value={input}
          placeholder={t('메시지를 입력하세요')}
          rows={1}
          disabled={access !== 'allowed'}
          onChange={(event) => setInput(event.target.value)}
          onKeyDown={(event) => {
            if (event.key === 'Enter' && !event.shiftKey && !event.nativeEvent.isComposing) {
              event.preventDefault()
              void send()
            }
          }}
        />
        <button
          type="button"
          className={`chat-room__send${canSend ? ' is-on' : ''}`}
          aria-label={t('보내기')}
          disabled={!canSend}
          onClick={() => void send()}
        >
          {isSending ? <div className="spinner" /> : <Icon name="arrow_upward" size={15} bold />}
        </button>
      </div>

      {errorMessage && (
        <div className="chat-room__error" role="alert">
          <strong>{t('오류')}</strong>
          <span>{errorMessage}</span>
          <button type="button" onClick={() => setErrorMessage(null)}>
            {t('확인')}
          </button>
        </div>
      )}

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
            {t('영상통화')}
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
 * 잠긴 사진은 원본 URL 이 그대로 오므로 화면에서 블러로 가린다. 가림은 표시일 뿐이라
 * 원본 보호는 아니다 — 서버가 blurred 본을 따로 내려주면 그때 이 블러를 걷는다.
 */
function PhotoBubble({
  message,
  name,
  photoUrl,
}: {
  message: Bubble
  name: string
  photoUrl: string | null
}) {
  const { locale, t } = useLocale()
  const locked = message.photo?.locked ?? false
  const cost = message.photo?.unlock_cost

  return (
    <div className="bubble-row">
      <Avatar url={photoUrl} name={name} size={32} />
      <div className="bubble-col">
        <div className="photo-bubble">
          {message.photo?.url ? (
            <img
              src={message.photo.url}
              alt={locked ? t('잠긴 사진') : (message.photo.title ?? '')}
              style={locked ? { filter: `blur(${LOCKED_PHOTO_BLUR_PX}px)` } : undefined}
            />
          ) : (
            <div className="photo-bubble__blank" />
          )}
          {locked && (
            <div className="photo-bubble__lock">
              <Icon name="lock" size={20} filled bold />
              {cost !== null && cost !== undefined && <span>{locale === 'ko-KR' ? `${cost} 크레딧으로 보기` : locale === 'ja-JP' ? `${cost}クレジットで見る` : locale === 'hi-IN' ? `${cost} क्रेडिट में देखें` : `View for ${cost} credits`}</span>}
            </div>
          )}
        </div>
        {message.photo?.title && !locked && (
          <span className="photo-bubble__title">{message.photo.title}</span>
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
