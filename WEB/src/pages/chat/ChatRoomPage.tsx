import { useCallback, useEffect, useRef, useState } from 'react'
import { useNavigate, useParams } from 'react-router-dom'
import { Avatar } from '../../components/Avatar'
import { Icon } from '../../components/Icon'
import { characterApi } from '../../api/characterApi'
import { conversationApi } from '../../api/conversationApi'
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
  const [errorMessage, setErrorMessage] = useState<string | null>(null)
  const [name, setName] = useState('')
  const [photoUrl, setPhotoUrl] = useState<string | null>(null)
  const [showMenu, setShowMenu] = useState(false)

  const nextId = useRef(1)
  const bottom = useRef<HTMLDivElement | null>(null)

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
          mapped.push({
            id: nextId.current++,
            fromMe: row.role === 'member' || row.role === 'user',
            text: row.content,
            kind: row.call_id !== null ? 'call' : 'normal',
          })
        }
        setMessages(mapped)
      })
      .catch(() => {
        // 이력이 없거나 인증 실패 — 빈 방으로 둔다(전송은 그대로 동작).
      })
    return () => controller.abort()
  }, [numericId])

  // 전송 후·수신 후 항상 끝으로. iOS 의 scrollTo(last) 재현.
  useEffect(() => {
    bottom.current?.scrollIntoView({ behavior: 'smooth', block: 'end' })
  }, [messages.length])

  /* ------------------------------ 전송 ------------------------------ */

  const append = useCallback((bubble: Omit<Bubble, 'id'>) => {
    setMessages((prev) => [...prev, { ...bubble, id: nextId.current++ }])
  }, [])

  const canSend = input.trim().length > 0 && !isSending

  const send = useCallback(async () => {
    const trimmed = input.trim()
    if (trimmed.length === 0 || isSending || !Number.isFinite(numericId)) return

    append({ fromMe: true, text: trimmed, kind: 'normal' })
    setInput('')
    setIsSending(true)
    try {
      const response = await conversationApi.send(numericId, trimmed)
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
    } finally {
      setIsSending(false)
    }
  }, [append, input, isSending, numericId])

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
          onClick={() => navigate(`/call/${characterId}/stage`)}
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
          {isSending && (
            <div className="chat-room__typing">
              <div className="spinner" />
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
