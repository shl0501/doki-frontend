import { useEffect, useMemo, useRef, useState, type CSSProperties, type MouseEvent, type ReactNode } from 'react'
import type { StageIntroChoice, StageIntroPanel, StageIntroPresentation } from '../api/types'
import { useLocale } from '../i18n/LocaleProvider'
import { knownStoryPanels } from './stageIntroFlow'
import './PhotoChatStory.css'

/**
 * 만남 전 이야기 · 사진 채팅(photo_chat) — docs/specs/2026-10-05-stage-photo-chat.md.
 * 승인 시안(docs/prototypes/stage-photo-chat-2026-10-05.html)의 `start()` 를 그대로 옮긴 렌더러다.
 * 문구·사진·순서·속도는 전부 서버 패널이 정하고, 이 파일에는 화면 고정 문구만 있다.
 *
 * ## 화면 누르기 — 한 번에 한 걸음
 * 오른쪽(화면 오른쪽 절반): 글이 써지는 중이면 그 글을 끝까지, 다 써졌으면 다음 글로.
 * 왼쪽: 지나간 글(어두운 화면의 글·장면 자막)을 거꾸로 다시 본다. 보는 동안 이야기는 멈추고,
 * 오른쪽을 눌러 앞으로 넘기다 지금 글에 닿으면 멈춘 자리부터 다시 흐른다. 채팅 화면은 지난
 * 말풍선이 이미 보이므로 왼쪽은 아무것도 하지 않는다.
 *
 * 예전에는 다 써진 글에서 누르면 다음 글이 타이핑 없이 한 번에 튀어나왔다("퍽"). 누름 하나가
 * 두 걸음(넘기기 + 다 보이기)을 했기 때문이다.
 */
export const PHOTO_CHAT_TIMING = {
  typing_ms: 600,
  message_gap_ms: 900,
  char_ms: 45,
  sub_char_ms: 55,
  prologue_hold_ms: 1000,
  sub_hold_ms: 900,
  photo_loading_ms: 1300,
  photo_hold_ms: 900,
  expand_ms: 750,
  crossfade_ms: 1600,
  choice_confirm_ms: 320,
}
export type PhotoChatTiming = typeof PHOTO_CHAT_TIMING

/** 서버 `timing` 으로 기본값을 덮는다. 모르는 키·숫자가 아닌 값은 버린다. */
export function photoChatTiming(override?: Record<string, number> | null): PhotoChatTiming {
  const result = { ...PHOTO_CHAT_TIMING }
  for (const key of Object.keys(result) as (keyof PhotoChatTiming)[]) {
    const value = override?.[key]
    if (typeof value === 'number' && Number.isFinite(value) && value >= 0) result[key] = value
  }
  return result
}

/** 시안 고정값 — 명세에 timing 키가 없는 간격들. */
const ERASE_MS = 14
const THOUGHT_HOLD_MS = 2200
const ENDING_CHAR_MS = 60

type ItemKind = 'sys' | 'her' | 'me' | 'think' | 'shot'
interface ChatItem { id: number; kind: ItemKind; text?: string; time?: string; image?: string; loading?: boolean }
/** slot: 버튼 자리를 비워 둔 위치(버튼 위 30)에 놓는다 — 첫마디, 또는 첫마디가 없는 편의 도착 자막. */
interface Caption { text: string; quote: boolean; ending: boolean; out: boolean; slot?: boolean }
interface Grow { image: string; left: number; top: number; width: number; height: number; full: boolean }
interface View {
  mode: 'prologue' | 'chat' | 'scene'
  proText: string
  pop: number
  banner: string | null
  items: ChatItem[]
  typing: boolean
  /** title 이 있으면 머리말에 그대로(채팅 없는 편 — 그녀에게 보내는 답장이 아니다). */
  sheet: { choices: StageIntroChoice[]; chosen: string | null; title: string | null } | null
  /** 채팅 없는 편: 어두운 화면이 걷히며 사진이 밝아지는 중. */
  darkOut: boolean
  bg: number
  /**
   * 바로 앞 장면 사진. 새 사진이 위에서 밝아지는 동안 **불투명하게 깔려 있는다** — 둘이 함께
   * 반투명해지면 앞 사진이 새 사진에 비쳐 잔상처럼 보였다(이서연 2·3번 사진).
   */
  prevBg: number
  /** 새 사진을 서서히가 아니라 바로 깐다. 말풍선 사진이 화면 가득 펼쳐져 덮고 있을 때. */
  bgCut: boolean
  /** 왼쪽을 눌러 다시 보는 지나간 글. null 이면 지금 글. */
  review: { text: string; quote: boolean; index: number; total: number } | null
  grow: Grow | null
  caption: Caption | null
  accept: boolean
}
const INITIAL: View = { mode: 'prologue', proText: '', pop: 0, banner: null, items: [], typing: false, sheet: null, darkOut: false, bg: -1, prevBg: -1, bgCut: false, review: null, grow: null, caption: null, accept: false }

export type PhotoChatPhase = 'prologue' | 'story' | 'arrival'

/** 화면 누르기를 러너에 잇는 손잡이. 러너가 마운트 때 채우고 언마운트 때 비운다. */
interface TapHandlers {
  skip: boolean
  wake: (() => void) | null
  banner: (() => void) | null
  choice: ((id: string) => void) | null
  /** 왼쪽 — 지나간 글 하나 뒤로. */
  back: (() => void) | null
  /** 오른쪽 — 다시 보는 중이면 한 글 앞으로 가고 true. 아니면 false(평소 넘기기). */
  forward: (() => boolean) | null
}
const NO_TAP: TapHandlers = { skip: false, wake: null, banner: null, choice: null, back: null, forward: null }
interface PhotoChatStoryProps {
  prologue: StageIntroPanel[]
  feed: StageIntroPanel[]
  presentation: StageIntroPresentation
  characterName: string
  /** 그녀 프로필 원형. 없으면 마지막 사진을 쓴다. */
  avatar?: string | null
  /** 사진이 하나도 없는 스테이지의 마지막 장면(무대 사진). */
  fallbackPhoto?: string | null
  canStart: boolean
  /** 통화 불가(잠김·클리어)일 때 받기 버튼 대신 보일 안내. */
  blockedText: string
  onStart: () => void
  onBack: () => void
  onPhase?: (phase: PhotoChatPhase) => void
}

const delay = (ms: number) => new Promise<void>(resolve => { window.setTimeout(resolve, ms) })
const nextFrame = () => new Promise<void>(resolve => { requestAnimationFrame(() => requestAnimationFrame(() => resolve())) })

/** "오후 2:47" → 2:47, 2:48 … 메시지마다 1분씩. 읽을 수 없으면 시간을 빼고 그린다. */
function clockFrom(time: string | undefined) {
  const match = time?.match(/(\d{1,2}):(\d{2})/)
  let step = 0
  return () => {
    if (!match) return undefined
    const total = Number(match[1]) * 60 + Number(match[2]) + step++
    const hour = Math.floor(total / 60) % 24
    return `${hour > 12 ? hour - 12 : hour}:${String(total % 60).padStart(2, '0')}`
  }
}

export function PhotoChatStory(props: PhotoChatStoryProps) {
  const { t } = useLocale()
  const [view, setView] = useState<View>(INITIAL)
  const root = useRef<HTMLDivElement>(null)
  const tap = useRef<TapHandlers>({ ...NO_TAP })
  const tempo = useMemo(() => photoChatTiming(props.presentation.timing), [props.presentation.timing])
  const storyPanels = useMemo(() => knownStoryPanels(props.feed), [props.feed])
  /** 장면 배경 목록: 패널의 PHOTO 순서 그대로. 사진이 없는 편은 무대 사진 → 프로필 사진 한 장, 둘 다 없으면 비운다(어두운 배경). */
  const scenePhotos = useMemo(() => {
    const photos = storyPanels.filter(p => p.type === 'PHOTO' && p.image).map(p => p.image as string)
    if (photos.length) return photos
    const fallback = props.fallbackPhoto || props.avatar
    return fallback ? [fallback] : []
  }, [storyPanels, props.fallbackPhoto, props.avatar])
  const face = props.avatar || storyPanels.filter(p => p.type === 'PHOTO' && p.image).at(-1)?.image || props.fallbackPhoto || null
  // 러너는 마운트 때 한 번만 돈다(부모가 스테이지마다 key 로 새로 마운트). 최신 값은 ref 로 읽는다.
  const input = useRef({ props, timing: tempo, story: storyPanels, scenes: scenePhotos, avatar: face })
  useEffect(() => { input.current = { props, timing: tempo, story: storyPanels, scenes: scenePhotos, avatar: face } })

  useEffect(() => {
    let alive = true
    const { props: initial, timing, story, scenes, avatar } = input.current
    const presentation = initial.presentation
    const reduced = window.matchMedia('(prefers-reduced-motion: reduce)').matches
    const prefetched: HTMLImageElement[] = []
    let nextId = 0
    /** 지나간 글(어두운 화면의 글·장면 자막). 왼쪽을 누르면 거꾸로 다시 본다. */
    const lines: { text: string; quote: boolean }[] = []
    /** 지금 화면의 글이 다 써져 `lines` 의 마지막이 됐는가. */
    let liveDone = false
    /** 다시 보는 중인 `lines` 위치. null 이면 이야기가 흐르는 중. */
    let review: number | null = null
    /**
     * 이야기의 모든 기다림은 여기를 지난다. 지난 글을 다시 보는 동안은 시간이 흐르지 않는다 —
     * 돌아왔을 때 멈춘 자리에서 그대로 잇는다. `until` 이 참이 되면 바로 끝난다(누름으로 깨우기).
     */
    const sleep = async (ms: number, until?: () => boolean) => {
      let left = ms
      while (alive && left > 0 && !until?.()) {
        const step = Math.min(15, left)
        await delay(step)
        if (review === null) left -= step
      }
    }
    const liveIndex = () => (liveDone ? lines.length - 1 : lines.length)
    const showReview = (index: number | null) => {
      review = index
      patch({ review: index === null ? null : { ...lines[index], index, total: lines.length } })
    }
    tap.current.back = () => {
      const from = review ?? liveIndex()
      if (from - 1 < 0) return
      showReview(from - 1)
    }
    tap.current.forward = () => {
      if (review === null) return false
      showReview(review + 1 >= liveIndex() ? null : review + 1)
      return true
    }
    /** 새 글이 써지기 시작한다. 다 써지면 `remember` 로 지나간 글에 넣는다. */
    const begin = () => { liveDone = false }
    const remember = (text: string, quote = false) => { lines.push({ text, quote }); liveDone = true }
    let lastText = ''
    const clock = clockFrom(presentation.time)
    let captionOn = false
    const patch = (next: Partial<View> | ((v: View) => Partial<View>)) => { if (alive) setView(v => ({ ...v, ...(typeof next === 'function' ? next(v) : next) })) }
    const phase = (p: PhotoChatPhase) => { if (alive) input.current.props.onPhase?.(p) }
    /** 다 써진 글을 잠시 둔다. 그동안 누르면(오른쪽) 바로 다음 글로 — 다음 글은 평소처럼 써진다. */
    const tapWait = async (ms: number) => {
      let woke = false
      tap.current.skip = false
      tap.current.wake = () => { woke = true }
      await sleep(ms, () => woke)
      tap.current.wake = null
      return woke
    }
    /** 한 글자씩. 쓰는 중 화면을 누르면(skip) 그 글을 한 번에 보인다 — 그 글까지만. */
    const typeInto = async (set: (text: string) => void, text: string, speed: number, thump = false) => {
      const letters = Array.from(text)
      tap.current.skip = false
      const finish = () => { set(text); if (thump && !reduced) patch(v => ({ pop: v.pop + 1 })) }
      if (reduced) { set(text); return }
      for (let i = 1; i <= letters.length; i++) {
        if (!alive) return
        if (tap.current.skip) { tap.current.skip = false; finish(); return }
        set(letters.slice(0, i).join(''))
        for (let wait = letters[i - 1] === '\n' ? speed * 4 : speed; wait > 0 && !tap.current.skip; wait -= 15) await sleep(Math.min(15, wait))
      }
    }
    /** 말풍선 하나를 쌓는다. id 는 업데이트 함수 밖에서 정한다(StrictMode 가 업데이트를 두 번 돌려도 같은 값). */
    const push = async (item: Omit<ChatItem, 'id'>, wait: number) => {
      const id = nextId++
      if (!alive) return id
      if (item.text) lastText = item.text
      patch(v => ({ items: [...v.items, { ...item, id }], typing: false }))
      await sleep(wait)
      return id
    }
    const herMessage = async (text: string) => {
      patch({ typing: true }); await sleep(timing.typing_ms); if (!alive) return
      await push({ kind: 'her', text, time: clock() }, timing.message_gap_ms)
    }
    const setCaption = (text: string, quote = false, ending = false) => { captionOn = true; patch({ caption: { text, quote, ending, out: false } }) }
    const fadeCaption = () => { captionOn = false; patch(v => ({ caption: v.caption && { ...v.caption, out: true } })) }
    /** 장면 자막 한 줄. 앞 자막이 떠 있으면 흐려진 뒤 바뀐다. */
    const subtitle = async (text: string, quote = false) => {
      if (captionOn) { fadeCaption(); await sleep(400); if (!alive) return }
      begin()
      setCaption('', quote)
      await typeInto(s => setCaption(s, quote), text, timing.sub_char_ms)
      if (!alive) return
      remember(text, quote)
      await tapWait(timing.sub_hold_ms)
    }
    const thought = async (text: string) => {
      if (modeNow() === 'scene') await subtitle(text)
      else if (modeNow() === 'prologue') await darkLine(text)
      else await push({ kind: 'think', text }, THOUGHT_HOLD_MS)
    }
    const prefetch = () => {
      for (const src of [...scenes, avatar]) {
        if (!src) continue
        const image = new Image()
        image.decoding = 'async'
        image.src = src
        prefetched.push(image)
      }
    }
    /** 사진 메시지가 말풍선 자리에서 화면 전체로 커진다. */
    const expandFrom = async (id: number, image: string) => {
      const frame = root.current?.getBoundingClientRect()
      const shot = root.current?.querySelector(`[data-shot="${id}"] img`)?.getBoundingClientRect()
      if (reduced || !frame || !shot) return
      patch({ grow: { image, left: shot.left - frame.left, top: shot.top - frame.top, width: shot.width, height: shot.height, full: false } })
      await nextFrame(); if (!alive) return
      patch(v => ({ grow: v.grow && { ...v.grow, full: true } }))
      await sleep(timing.expand_ms)
    }
    const at: { mode: View['mode'] } = { mode: 'prologue' }
    const modeNow = (): View['mode'] => at.mode
    const enterScene = (index: number) => { at.mode = 'scene'; patch({ mode: 'scene', bg: index, items: [], typing: false, sheet: null, darkOut: false, proText: '' }) }
    /** 채팅·말풍선 없이 장면으로: 어두운 화면이면 걷히며 사진이 밝아지고(crossfade_ms), 채팅이면 바로 바뀐다. 사진이 없으면 어두운 배경 그대로. */
    const revealScene = async (index: number) => {
      if (modeNow() === 'prologue') {
        await eraseDark(); if (!alive) return
        patch(v => ({ prevBg: v.bg, bg: index, bgCut: false, darkOut: true }))
        await sleep(reduced ? 0 : timing.crossfade_ms); if (!alive) return
        enterScene(index)
        await sleep(400)
      } else {
        enterScene(index)
        await sleep(600)
      }
    }
    const choose = (choices: StageIntroChoice[], title: string | null) => new Promise<StageIntroChoice | null>(resolve => {
      patch({ sheet: { choices, chosen: null, title } })
      tap.current.choice = id => { tap.current.choice = null; resolve(choices.find(c => c.id === id) ?? null) }
    })
    const ending = async (arrival?: StageIntroPanel) => {
      phase('arrival')
      if (modeNow() !== 'scene') {
        await revealScene(scenes.length - 1); if (!alive) return
      }
      if (arrival?.text) {
        await subtitle(arrival.text)
        await sleep(Math.max(0, 1100 - timing.sub_hold_ms)); if (!alive) return
      }
      fadeCaption(); await sleep(700); if (!alive) return
      patch({ caption: null }); await sleep(250); if (!alive) return
      const line = presentation.ending_line?.trim()
      // 첫마디가 없는 편: 빈 화면에 버튼만 남지 않게, 도착 자막을 버튼 위 자리에 다시 둔다.
      if (!line && arrival?.text) {
        captionOn = true
        patch({ caption: { text: arrival.text, quote: false, ending: false, out: false, slot: true } })
      }
      if (line) {
        setCaption('', true, true)
        await typeInto(s => setCaption(s, true, true), line, ENDING_CHAR_MS)
        await sleep(500); if (!alive) return
      }
      patch({ accept: true })
    }

    /** 어두운 화면 가운데 글(프롤로그, 그리고 채팅 없는 편의 첫 사진 전까지). */
    let proShown = ''
    const setPro = (text: string) => { proShown = text; patch({ proText: text }) }
    /**
     * 앞 문장을 뒤에서부터 빠르게 지운다. 지우는 중 누르면 바로 비우고 다음 문장으로 — 다음 문장은
     * 평소처럼 써진다(예전에는 한 번에 튀어나왔다).
     */
    const eraseDark = async () => {
      if (!proShown) return
      if (reduced) { setPro(''); return }
      tap.current.skip = false
      let skipped = false
      const letters = Array.from(proShown)
      for (let i = letters.length; i >= 0; i--) {
        if (!alive) return
        if (tap.current.skip) { tap.current.skip = false; skipped = true; break }
        setPro(letters.slice(0, i).join('')); await sleep(ERASE_MS)
      }
      setPro('')
      if (!skipped) await sleep(300)
    }
    const darkLine = async (text: string) => {
      await eraseDark(); if (!alive) return
      begin()
      await typeInto(setPro, text, timing.char_ms, true)
      if (!alive) return
      remember(text)
      await tapWait(timing.prologue_hold_ms)
    }
    const hasChat = story.some(p => p.type === 'MESSAGE')

    const run = async () => {
      phase('prologue')
      await sleep(400)
      for (const line of initial.prologue) {
        if (!alive) return
        if (line.text) await darkLine(line.text)
      }
      if (!alive) return
      // 채팅 없는 편(본편에 MESSAGE 가 없다): 배너·채팅방 없이 어두운 화면에 머문다.
      if (!hasChat) {
        phase('story')
        prefetch()
      } else {
      // 알림 배너: 본편 첫 MESSAGE. 눌러야 채팅으로 간다.
      const first = story.find(p => p.type === 'MESSAGE')?.text
      if (first) {
        await sleep(300); if (!alive) return
        patch({ banner: first })
        await new Promise<void>(resolve => { tap.current.banner = () => { tap.current.banner = null; resolve() } })
        if (!alive) return
      }
      at.mode = 'chat'
      phase('story')
      prefetch()
      patch({ mode: 'chat', banner: null, proText: '' })
      await sleep(500)
      if (presentation.time) await push({ kind: 'sys', text: presentation.time }, 300)
      }

      let photoNo = 0
      for (const panel of story) {
        if (!alive) return
        if (panel.type === 'MESSAGE') {
          if (!panel.text) continue
          if (modeNow() === 'scene') await subtitle(panel.text, true)
          else await herMessage(panel.text)
        } else if (panel.type === 'MONOLOGUE' || panel.type === 'TRANSITION') {
          if (panel.text) await thought(panel.text)
        } else if (panel.type === 'CHOICE') {
          const choice = await choose(panel.choices ?? [], hasChat ? null : (panel.text ?? null))
          if (!alive || !choice) return
          patch(v => ({ sheet: v.sheet && { ...v.sheet, chosen: choice.id } }))
          await sleep(timing.choice_confirm_ms); if (!alive) return
          patch({ sheet: null })
          const inner = choice.response_type === 'MONOLOGUE'
          if (modeNow() === 'prologue') {
            await darkLine(choice.text)
            if (choice.response) await darkLine(choice.response)
          } else if (modeNow() === 'scene') {
            // 그녀에게 건넨 말(반응이 MESSAGE)일 때만 따옴표. 속마음 선택은 그대로.
            await subtitle(choice.text, !inner)
            if (choice.response) await subtitle(choice.response, !inner)
          } else {
            await push({ kind: 'me', text: choice.text, time: clock() }, 500)
            if (choice.response) {
              if (inner) await push({ kind: 'think', text: choice.response }, THOUGHT_HOLD_MS)
              else await herMessage(choice.response)
            }
          }
        } else if (panel.type === 'PHOTO') {
          if (!panel.image) continue
          const index = photoNo++
          if (modeNow() === 'prologue') {
            await revealScene(index)
          } else if (modeNow() !== 'scene') {
            // 그녀가 사진을 보낸다: 입력 중 → 사진 받는 중 → 선명 → 화면 가득 펼침
            await sleep(Math.max(900, Array.from(lastText).length * 30)); if (!alive) return
            patch({ typing: true }); await sleep(timing.typing_ms); if (!alive) return
            const id = await push({ kind: 'shot', image: panel.image, time: clock(), loading: true }, timing.photo_loading_ms); if (!alive) return
            patch(v => ({ items: v.items.map(item => item.id === id ? { ...item, loading: false } : item) }))
            await sleep(500 + timing.photo_hold_ms); if (!alive) return
            // 펼쳐지는 사진이 화면을 덮으니 배경은 바로 깐다. 서서히 깔면 덮개를 걷는 순간 아직
            // 반투명한 배경 너머로 앞 화면이 비쳤다.
            patch(v => ({ prevBg: v.bg, bg: index, bgCut: true }))
            await expandFrom(id, panel.image); if (!alive) return
            enterScene(index)
            await nextFrame(); patch({ grow: null })
            await sleep(400)
          } else {
            await sleep(300); if (!alive) return
            fadeCaption(); patch(v => ({ prevBg: v.bg, bg: index, bgCut: false }))
            await sleep(900); if (!alive) return
            patch({ caption: null }); await sleep(600)
          }
        } else if (panel.type === 'ARRIVAL') {
          await ending(panel)
          return
        }
      }
      if (alive) await ending()
    }
    void run()
    return () => {
      alive = false
      prefetched.length = 0
      tap.current = { ...NO_TAP }
    }
  }, [])

  /**
   * 화면 누르기(버튼·배너는 제외). 오른쪽 = 한 걸음 앞으로(써지는 글은 끝까지, 다 써진 글은 다음으로),
   * 왼쪽 = 지나간 글 다시 보기. 채팅 화면은 지난 말풍선이 보이므로 어디를 눌러도 앞으로다.
   */
  const onTap = (event: MouseEvent<HTMLDivElement>) => {
    if ((event.target as Element).closest('button,[data-tap]')) return
    const frame = event.currentTarget.getBoundingClientRect()
    const left = event.clientX - frame.left < frame.width / 2
    if (left && view.mode !== 'chat') { tap.current.back?.(); return }
    if (tap.current.forward?.()) return
    if (tap.current.wake) tap.current.wake()
    else tap.current.skip = true
  }
  const name = props.characterName
  const picture = (size: string) => face ? <span className={`pc-avatar ${size}`}><img src={face} alt="" /></span> : <span className={`pc-avatar ${size}`} />
  const back = (light: boolean) => <button type="button" className={`pc-back ${light ? 'pc-back--light' : ''}`} aria-label={t('뒤로가기')} onClick={props.onBack}>
    <svg width="24" height="24" viewBox="0 0 24 24" fill="none" aria-hidden="true"><path d="M15 5l-7 7 7 7" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" /></svg>
  </button>
  const sheetTitle = view.sheet?.title || t('storyIntro.replyTo').replace('{name}', name)
  const sheet = view.sheet && <div className="pc-sheet" role="group" aria-label={sheetTitle}>
    <span className="pc-sheet__grab" aria-hidden="true" />
    <div className="pc-sheet__head">{!view.sheet.title && picture('pc-avatar--24')}<b>{sheetTitle}</b></div>
    {view.sheet.choices.map((choice, i) => {
      const chosen = view.sheet?.chosen === choice.id
      const dim = view.sheet?.chosen != null && !chosen
      return <button key={choice.id} type="button" className={`pc-option ${chosen ? 'is-chosen' : ''} ${dim ? 'is-dim' : ''}`}
        style={{ animationDelay: `${120 + i * 90}ms` }} disabled={view.sheet?.chosen != null}
        onClick={() => tap.current.choice?.(choice.id)}>
        <span className="pc-option__radio" aria-hidden="true" /><span className="pc-option__text">{choice.text}</span><span className="pc-option__send">{t('storyIntro.send')}</span>
      </button>
    })}
  </div>
  const caption = view.caption
  const reviewLabel = view.review
    ? t('storyIntro.previousLine').replace('{n}', String(view.review.index + 1)).replace('{total}', String(view.review.total))
    : ''
  const style = { '--pc-crossfade': `${tempo.crossfade_ms}ms`, '--pc-expand': `${tempo.expand_ms}ms` } as CSSProperties

  return <div ref={root} className="photo-chat" data-mode={view.mode} style={style} onClick={onTap}>
    <div className={`pc-scenes ${view.bgCut ? 'is-cut' : ''}`} aria-hidden="true">
      {scenePhotos.map((src, i) => <img key={`${i}-${src}`} src={src} alt="" className={i === view.bg ? 'is-on' : i === view.prevBg ? 'is-prev' : ''} />)}
    </div>

    {view.mode === 'prologue' && <section className={`pc-prologue ${view.darkOut ? 'is-out' : ''} ${view.sheet ? 'is-picking' : ''}`} aria-label={t('storyIntro.prologue')}>
      <div className="pc-prologue__bar">{back(true)}
        <button type="button" className="pc-skip" disabled={!props.canStart} onClick={props.onStart}>{t('storyIntro.skipShort')}</button>
      </div>
      {view.review && <span className="pc-review">{reviewLabel}</span>}
      <p key={view.pop} className={`pc-prologue__text ${view.pop ? 'is-pop' : ''} ${view.review ? 'is-review' : ''}`} aria-live="polite">{view.review ? view.review.text : view.proText}</p>
      {view.banner && <button type="button" data-tap="banner" className="pc-banner" onClick={() => tap.current.banner?.()}>
        {picture('pc-avatar--48')}
        <span className="pc-banner__body">
          <span className="pc-banner__meta"><b>{name}</b><span>PING · {t('storyIntro.now')}</span></span>
          <span className="pc-banner__text">{view.banner}</span>
        </span>
      </button>}
      {view.sheet && <div className="pc-prologue__sheet">{sheet}</div>}
    </section>}

    {view.mode === 'chat' && <section className={`pc-chat ${view.sheet ? 'is-picking' : ''}`} aria-label={name}>
      <header className="pc-chat__head">{back(false)}{picture('pc-avatar--30')}<b>{name}</b>
        <button type="button" className="pc-chat__skip" disabled={!props.canStart} onClick={props.onStart}>{t('storyIntro.skipShort')}</button>
      </header>
      <div className="pc-chat__messages" aria-live="polite">
        {view.items.map(item => <ChatRow key={item.id} item={item} picture={picture('pc-avatar--30')} thoughtLabel={t('storyIntro.thought')} />)}
        {view.typing && <span className="pc-typing" aria-hidden="true"><i /><i /><i /></span>}
      </div>
      <div className="pc-chat__bottom">{sheet || <div className="pc-chat__input">{t('메시지 입력...')}</div>}</div>
    </section>}

    {view.mode === 'scene' && <section className={`pc-scene ${view.accept || caption?.ending || caption?.slot ? 'has-accept' : ''}`} aria-label={t('storyIntro.photo')}>
      <div className="pc-scene__bar">{back(true)}</div>
      <div className="pc-scene__bottom">
        <div className="pc-caption-box" aria-live="polite">
          {view.review
            ? <p className="pc-caption is-review"><span className="pc-review">{reviewLabel}</span>{view.review.quote ? `“${view.review.text}”` : view.review.text}</p>
            : caption && caption.text && <p className={`pc-caption ${caption.ending ? 'pc-caption--ending' : ''} ${caption.out ? 'is-out' : ''}`}>
                {caption.quote ? `“${caption.text}”` : caption.text}
              </p>}
        </div>
        {view.accept && (props.canStart
          ? <button type="button" className="pc-start" onClick={props.onStart}>
              <span className="pc-start__icon" aria-hidden="true"><svg width="12" height="12" viewBox="0 0 24 24" fill="currentColor"><path d="M7 4.5v15l13-7.5z" /></svg></span>
              {t('storyIntro.startTalk')}
            </button>
          : <p className="pc-blocked">{props.blockedText}</p>)}
        {!view.accept && (caption?.ending || caption?.slot) && <span className="pc-start-slot" aria-hidden="true" />}
        {sheet}
      </div>
    </section>}

    {view.grow && <div className={`pc-grow ${view.grow.full ? 'is-full' : ''}`} aria-hidden="true"
      style={view.grow.full ? undefined : { left: view.grow.left, top: view.grow.top, width: view.grow.width, height: view.grow.height }}>
      <img src={view.grow.image} alt="" />
    </div>}
  </div>
}

function ChatRow({ item, picture, thoughtLabel }: { item: ChatItem; picture: ReactNode; thoughtLabel: string }) {
  if (item.kind === 'sys') return <div className="pc-sys">{item.text}</div>
  if (item.kind === 'think') return <div className="pc-think"><small>{thoughtLabel}</small>{item.text}</div>
  if (item.kind === 'me') return <div className="pc-me">{item.time && <span className="pc-time">{item.time}</span>}<div className="pc-bubble pc-bubble--me">{item.text}</div></div>
  return <div className="pc-her">{picture}
    {item.kind === 'shot'
      ? <div className={`pc-shot ${item.loading ? 'is-loading' : ''}`} data-shot={item.id}><img src={item.image} alt="" /><span className="pc-shot__spin" /></div>
      : <div className="pc-bubble">{item.text}</div>}
    {item.time && <span className="pc-time">{item.time}</span>}
  </div>
}
