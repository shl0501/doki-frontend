import { useCallback, useEffect, useRef, useState } from 'react'
import { useNavigate, useParams } from 'react-router-dom'
import { Avatar } from '../../components/Avatar'
import { Icon } from '../../components/Icon'
import { characterApi } from '../../api/characterApi'
import { conversationApi } from '../../api/conversationApi'
import { streamConversation, StreamError } from '../../api/conversationStreamApi'
import { openVideoCall } from '../../call/openVideoCall'
import { takeSentence } from '../../domain/sentences'
import type { ChatPhoto } from '../../api/types'
import { LOCKED_PHOTO_BLUR_PX } from '../../config/constants'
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
  const { characterId = '' } = useParams()
  const navigate = useNavigate()
  const numericId = Number.parseInt(characterId, 10)

  const [messages, setMessages] = useState<Bubble[]>([])
  const [input, setInput] = useState('')
  const [isSending, setIsSending] = useState(false)
  /** 아직 확정되지 않은 초안 꼬리. 흐린 점선 말풍선으로 그린다. */
  const [draft, setDraft] = useState<string | null>(null)
  const [errorMessage, setErrorMessage] = useState<string | null>(null)
  const [name, setName] = useState('')
  const [photoUrl, setPhotoUrl] = useState<string | null>(null)
  const [showMenu, setShowMenu] = useState(false)

  const nextId = useRef(1)
  const bottom = useRef<HTMLDivElement | null>(null)
  /** 스트림이 도중에 끊겨도 이미 붙은 말풍선은 서버에 저장돼 있다 — 재전송 판단용. */
  const hasStreamedReply = useRef(false)

  /* ------------------------------ 로드 ------------------------------ */

  useEffect(() => {
    if (!Number.isFinite(numericId)) return
    const controller = new AbortController()
    void characterApi
      .profile(numericId, controller.signal)
      .then((detail) => {
        setName(detail.name ?? '')
        setPhotoUrl(detail.profile_photo_url)
      })
      .catch(() => {
        /* 기본 아트로 떨어진다 */
      })
    return () => controller.abort()
  }, [numericId])

  useEffect(() => {
    if (!Number.isFinite(numericId)) return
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
        // 이력이 없거나 인증 실패 — 빈 방으로 둔다(전송은 그대로 동작).
      })
    return () => controller.abort()
  }, [numericId])

  // 전송 후·수신 후·초안이 자라는 동안 항상 끝으로. iOS 의 scrollTo(last/draftAnchor) 재현.
  useEffect(() => {
    bottom.current?.scrollIntoView({ behavior: 'smooth', block: 'end' })
  }, [messages.length, draft])

  /* ------------------------------ 전송 ------------------------------ */

  const append = useCallback((bubble: Omit<Bubble, 'id'>) => {
    setMessages((prev) => [...prev, { ...bubble, id: nextId.current++ }])
  }, [])

  const removeLast = useCallback((count: number) => {
    if (count <= 0) return
    setMessages((prev) => prev.slice(0, Math.max(0, prev.length - count)))
  }, [])

  const canSend = input.trim().length > 0 && !isSending

  /**
   * SSE 로 답변을 받아 문장이 완성될 때마다 말풍선을 붙인다 — iOS `streamReply` 포팅.
   *
   * **말풍선은 `draft_delta` 를 보고 붙인다.** `sentence` 는 생성이 끝난 뒤에야
   * 한꺼번에 오는데(실측 7문장이 10ms 안에), 그걸 기다리면 화면에는 통째로 튀어나온다.
   * 초안은 0.9초에 걸쳐 흘러오므로 여기서 문장을 잘라야 한 줄씩 쌓인다.
   * `output_ready` 는 대조용 — 서버가 확정한 문장이 내가 그린 것과 다르면 바로잡는다.
   */
  const streamReply = useCallback(
    async (message: string) => {
      hasStreamedReply.current = false
      setDraft(null)
      let pending = '' // 아직 문장이 안 된 꼬리
      let shownCount = 0 // 초안에서 그려 낸 말풍선 수
      const shownTexts: string[] = []

      for await (const event of streamConversation(characterId, message)) {
        switch (event.type) {
          case 'draft_delta': {
            pending += event.text
            // 문장 부호가 나온 만큼 끊어서 말풍선으로 굳힌다.
            for (;;) {
              const [sentence, rest] = takeSentence(pending)
              pending = rest
              if (sentence === null) break
              append({ fromMe: false, text: sentence, kind: 'normal' })
              shownTexts.push(sentence)
              shownCount += 1
              hasStreamedReply.current = true
            }
            // 아직 문장이 안 된 꼬리는 흐린 초안으로 바로 보여 준다.
            setDraft(pending.length > 0 ? pending : null)
            break
          }
          case 'draft_reset':
            // 초안이 무효가 됐다. 그려 둔 말풍선까지 걷어내고 다시 받는다.
            removeLast(shownCount)
            shownCount = 0
            shownTexts.length = 0
            pending = ''
            setDraft(null)
            hasStreamedReply.current = false
            break
          case 'sentence':
            // 표시는 초안이 이미 했다. 여기서는 아무것도 그리지 않는다.
            break
          case 'output_ready': {
            setDraft(null)
            // 서버가 확정한 문장으로 맞춘다. 초안으로 그린 것과 다르면
            // (안전 가드가 고쳤거나 끊겼다 이어붙은 경우) 그 부분만 다시 그린다.
            const tail = pending.trim()
            const differs =
              event.segments.length !== shownTexts.length ||
              event.segments.some((text, i) => text !== shownTexts[i])
            if (event.segments.length > 0 && (differs || tail.length > 0)) {
              removeLast(shownCount)
              for (const text of event.segments) append({ fromMe: false, text, kind: 'normal' })
            }
            pending = ''
            hasStreamedReply.current = event.segments.length > 0 || shownCount > 0
            break
          }
          case 'failed':
            removeLast(shownCount)
            setDraft(null)
            throw new StreamError(200, event.code)
        }
      }
    },
    [append, characterId, removeLast],
  )

  /** 기존 방식. 답변이 다 만들어질 때까지 기다렸다가 한 번에 받는다. */
  const sendWithoutStreaming = useCallback(
    async (message: string) => {
      try {
        const response = await conversationApi.send(numericId, message)
        // 답변은 세그먼트로 쪼개져 온다(ADR-0009) — 말풍선도 그대로 나눠 붙인다.
        for (const item of response.replies ?? []) {
          if (item.reply.length === 0) continue
          append({ fromMe: false, text: item.reply, kind: 'normal' })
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
        setErrorMessage(error instanceof Error ? error.message : '메시지 전송에 실패했습니다.')
      }
    },
    [append, numericId],
  )

  const send = useCallback(async () => {
    const trimmed = input.trim()
    if (trimmed.length === 0 || isSending || !Number.isFinite(numericId)) return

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
  }, [append, input, isSending, numericId, sendWithoutStreaming, streamReply])

  return (
    <div className="chat-room" onClick={() => setShowMenu(false)}>
      <header className="chat-room__header">
        <button type="button" className="chat-room__back" aria-label="뒤로" onClick={() => navigate(-1)}>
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
          영상통화
        </button>
        <button
          type="button"
          className="chat-room__more"
          aria-label="더보기"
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
                {item}
              </button>
            ))}
          </div>
        )}
      </header>

      <div className="chat-room__scroll">
        <div className="chat-room__messages">
          {messages.map((message) =>
            message.kind === 'divider' ? (
              <CallDivider key={message.id} text={message.text} />
            ) : message.kind === 'photo' ? (
              <PhotoBubble key={message.id} message={message} name={name} photoUrl={photoUrl} />
            ) : (
              <TextBubble key={message.id} message={message} name={name} photoUrl={photoUrl} />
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

      {/* 요청 칩은 아직 서버 동작이 없다 — iOS 와 같이 no-op 으로 자리만 지킨다. */}
      <div className="chat-room__chips">
        <button type="button">이미지 요청</button>
        <button type="button">영상 요청</button>
      </div>

      <div className="chat-room__composer">
        <textarea
          value={input}
          placeholder="메시지를 입력하세요"
          rows={1}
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
          aria-label="보내기"
          disabled={!canSend}
          onClick={() => void send()}
        >
          {isSending ? <div className="spinner" /> : <Icon name="arrow_upward" size={15} bold />}
        </button>
      </div>

      {errorMessage && (
        <div className="chat-room__error" role="alert">
          <strong>오류</strong>
          <span>{errorMessage}</span>
          <button type="button" onClick={() => setErrorMessage(null)}>
            확인
          </button>
        </div>
      )}
    </div>
  )
}

/* ----------------------------- 말풍선 ----------------------------- */

function TextBubble({
  message,
  name,
  photoUrl,
}: {
  message: Bubble
  name: string
  photoUrl: string | null
}) {
  const isCall = message.kind === 'call'
  return (
    <div className={`bubble-row${message.fromMe ? ' is-mine' : ''}`}>
      {!message.fromMe && <Avatar url={photoUrl} name={name} size={32} />}
      <div className="bubble-col">
        {isCall && (
          <span className="bubble__call-tag">
            <Icon name="videocam" size={9} filled bold />
            영상통화
          </span>
        )}
        <div className={`bubble${message.fromMe ? ' bubble--mine' : ''}${isCall ? ' bubble--call' : ''}`}>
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
              alt={locked ? '잠긴 사진' : (message.photo.title ?? '')}
              style={locked ? { filter: `blur(${LOCKED_PHOTO_BLUR_PX}px)` } : undefined}
            />
          ) : (
            <div className="photo-bubble__blank" />
          )}
          {locked && (
            <div className="photo-bubble__lock">
              <Icon name="lock" size={20} filled bold />
              {cost !== null && cost !== undefined && <span>{cost} 크레딧으로 보기</span>}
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
