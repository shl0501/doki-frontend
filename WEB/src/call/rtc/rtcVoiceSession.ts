import { BRIDGE_BASE_URL, GATEWAY_BASE_URL, TTS_DELIVERY, VOICE_BASE_URL } from '../../config/env'
import { VOICE_SET } from '../../config/constants'
import type { GatewayConfig, GatewaySessionAnswer } from '../../api/types'
import { ensureAudioContext, peekAudioContext } from './audioContext'

/**
 * 통화 음성을 WebRTC 로 받는 회선. iOS `RtcVoiceSession.swift` 이식.
 *
 * 세션은 **앱이 연다** — 게이트웨이가 offer 를 만들 수 없어서다(WebRTC 는 부르는 쪽이
 * offer 를 낸다). 대신 무엇을 말할지는 서버가 정한다. 앱은 회선만 열어 두고 기다린다.
 *
 * 순서:
 *   1. `GET /gateway/api/config`   어느 인스턴스에 붙고 어떤 ICE 를 쓸지 배정받는다
 *   2. `POST /gateway/api/session` offer 를 보내고 answer 와 session_id 를 받는다
 *   3. `POST /bridge/session`      client_id → session_id. 이걸 알아야 서버가 발화를 쏜다
 *
 * ### 브라우저 특유의 함정 (streaming-gateway/eval/web/js/session.js 에서 검증)
 * Chrome 은 원격 스트림이 **HTMLMediaElement 에 붙어 있지 않으면**
 * `createMediaStreamSource` 가 무음을 낸다. 그래서 `<audio muted>` 에 붙여 두고,
 * 실제 소리는 WebAudio 그래프가 낸다. `muted` 를 빼면 소리가 두 번 난다.
 *
 * ### 옵저버 패턴
 * 화면은 `subscribe` 로 상태 변화만 받는다. `pc`·`AudioContext` 같은 내부는 노출하지
 * 않는다 — 화면이 그걸 직접 만지면 정리 책임이 두 곳으로 갈라진다.
 */
export type RtcState = 'idle' | 'connecting' | 'connected' | 'failed' | 'closed'

type Listener = (state: RtcState) => void

/** iOS `waitForGathering`: 후보가 하나라도 모이면 0.5초 여유만 주고 진행. 상한 5초. */
const GATHER_FIRST_CANDIDATE_GRACE_MS = 500
const GATHER_MAX_MS = 5000

export class RtcVoiceSession {
  /**
   * 이 회선을 가리키는 이름. **세션보다 오래 산다** —
   * 망이 끊겨 세션이 갈려도 서버는 이 값으로 같은 사용자를 찾는다.
   */
  readonly clientId: string

  private state: RtcState = 'idle'
  private listeners = new Set<Listener>()

  private pc: RTCPeerConnection | null = null
  private sessionId: string | null = null
  private instanceUrl: string | null = null

  /** Chrome 무음 방지용. 실제 소리는 WebAudio 가 낸다. */
  private sink: HTMLAudioElement | null = null
  private source: MediaStreamAudioSourceNode | null = null
  private analyser: AnalyserNode | null = null
  private gain: GainNode | null = null

  private closed = false

  /**
   * connect 시도의 세대. close() 나 새 connect() 가 올리면 진행 중이던 시도는
   * 다음 await 에서 스스로 접고 뒷정리한다(서버 세션 DELETE·로컬 pc close).
   * React StrictMode 가 이펙트를 setup→cleanup→setup 으로 재생해도, 이 덕에
   * 첫 시도가 세션을 흘리지 않고 두 번째 setup 의 connect 가 정상 연결된다.
   */
  private generation = 0

  constructor() {
    this.clientId = `call-${crypto.randomUUID().slice(0, 8)}`
  }

  /* ----------------------------- 관찰 ----------------------------- */

  subscribe(listener: Listener): () => void {
    this.listeners.add(listener)
    listener(this.state)
    return () => {
      this.listeners.delete(listener)
    }
  }

  private setState(next: RtcState): void {
    if (this.state === next) return
    this.state = next
    for (const listener of this.listeners) listener(next)
  }

  get isConnected(): boolean {
    return this.state === 'connected'
  }

  /** speechActivity 가 RMS 를 읽는 노드. 연결 전에는 null 이다. */
  get analyserNode(): AnalyserNode | null {
    return this.analyser
  }

  /* ----------------------------- 열기 ----------------------------- */

  async connect(): Promise<void> {
    if (this.pc) return
    // close() 뒤에도 같은 인스턴스로 다시 열 수 있어야 한다 — 한 번 닫혔다고 영구
    // 폐기하면 StrictMode 재생(setup→cleanup→setup)의 두 번째 connect 가 영영 무시된다.
    this.closed = false
    const gen = ++this.generation
    const alive = () => !this.closed && this.generation === gen
    this.setState('connecting')

    let pc: RTCPeerConnection | null = null
    let openedSessionId: string | null = null
    try {
      const config = await this.fetchConfig()
      if (!alive()) return

      pc = new RTCPeerConnection({
        iceServers: (config.ice_servers ?? []).map((server) => ({
          urls: server.urls,
          username: server.username ?? undefined,
          credential: server.credential ?? undefined,
        })),
        iceTransportPolicy: config.force_relay ? 'relay' : 'all',
      })
      this.pc = pc

      // 받기만 한다. 마이크는 안 쓴다 — 사용자 발화는 텍스트로 온다.
      // getUserMedia 를 안 부르므로 **권한 프롬프트도 안 뜬다.**
      pc.addTransceiver('audio', { direction: 'recvonly' })

      pc.ontrack = (event) => {
        if (!alive()) return
        const [stream] = event.streams
        if (event.track.kind === 'audio' && stream) this.attachAudio(stream)
      }

      const currentPc = pc
      pc.onconnectionstatechange = () => {
        if (!alive()) return
        switch (currentPc.connectionState) {
          case 'connected':
            this.setState('connected')
            break
          case 'failed':
            this.setState('failed')
            break
          case 'disconnected':
          case 'closed':
            this.setState('closed')
            break
          default:
            break
        }
      }

      const offer = await pc.createOffer()
      await pc.setLocalDescription(offer)
      // 후보를 다 모은 뒤 한 번에 보낸다(비-trickle). 게이트웨이(aiortc)가 그 형태를 받는다.
      await this.waitForGathering(pc)
      if (!alive()) return

      const answer = await this.openSession(pc.localDescription?.sdp ?? offer.sdp ?? '')
      openedSessionId = answer.session_id
      if (!alive()) return

      this.sessionId = answer.session_id
      this.instanceUrl = answer.instance_url ?? GATEWAY_BASE_URL
      await pc.setRemoteDescription({ type: 'answer', sdp: answer.sdp })

      // pull 모드에서는 등록이 필요 없다 — 게이트웨이가 offer 의 client_id 로
      // 통역표(rtcgw:client:{id})를 Redis 에 직접 게시하고 voice-service 가 읽는다.
      if (TTS_DELIVERY === 'bridge') {
        await this.registerWithBridge(answer.session_id, this.instanceUrl)
      }
    } catch {
      // 재연결은 하지 않는다(iOS 패리티). 다음 턴이 mp3 폴백으로 간다.
      if (alive()) {
        this.setState('failed')
        this.teardown()
      }
    } finally {
      if (!alive()) {
        // 버려진 시도의 뒷정리 — 서버 세션과 로컬 pc 를 흘리지 않는다.
        if (openedSessionId && this.sessionId !== openedSessionId) {
          void fetch(`${GATEWAY_BASE_URL}/api/session/${openedSessionId}`, {
            method: 'DELETE',
          }).catch(() => {})
        }
        if (pc && this.pc !== pc) {
          try {
            pc.close()
          } catch {
            /* 이미 닫힌 pc */
          }
        }
      }
    }
  }

  /**
   * 후보 수집을 기다리되 **오래 기다리지 않는다.**
   *
   * TURN relay 후보는 라우팅 안 되는 인터페이스 때문에 수집이 영영 안 끝날 수 있고,
   * 그러면 상한 5초를 매번 다 태운다 — 통화 초반 메시지가 전부 mp3 폴백(+1.6초)을
   * 무는 원인이었다. 로컬 게이트웨이는 호스트 후보만 있어도 붙으므로, 후보가 하나라도
   * 모이면 0.5초 여유만 주고 진행한다.
   */
  private waitForGathering(pc: RTCPeerConnection): Promise<void> {
    if (pc.iceGatheringState === 'complete') return Promise.resolve()

    return new Promise<void>((resolve) => {
      let settled = false
      let graceTimer: number | null = null

      const finish = () => {
        if (settled) return
        settled = true
        if (graceTimer !== null) window.clearTimeout(graceTimer)
        window.clearTimeout(hardTimer)
        pc.removeEventListener('icegatheringstatechange', onStateChange)
        pc.removeEventListener('icecandidate', onCandidate)
        resolve()
      }

      const onStateChange = () => {
        if (pc.iceGatheringState === 'complete') finish()
      }
      const onCandidate = (event: RTCPeerConnectionIceEvent) => {
        if (!event.candidate || graceTimer !== null) return
        graceTimer = window.setTimeout(finish, GATHER_FIRST_CANDIDATE_GRACE_MS)
      }

      const hardTimer = window.setTimeout(finish, GATHER_MAX_MS)
      pc.addEventListener('icegatheringstatechange', onStateChange)
      pc.addEventListener('icecandidate', onCandidate)
    })
  }

  /**
   * 원격 오디오를 붙인다.
   *
   * `<audio muted>` 는 Chrome 함정 회피용이고, 실제 가청 경로는
   * MediaStreamSource → Analyser → Gain → destination 이다.
   * Analyser 를 중간에 두는 이유는 speechActivity 가 **실제로 나가는 소리**를 재기
   * 위해서다 — iOS 는 글자 수로 추정했지만 브라우저는 잴 수 있다.
   */
  private attachAudio(stream: MediaStream): void {
    const sink = document.createElement('audio')
    sink.srcObject = stream
    sink.muted = true // 필수: 없으면 WebAudio 가 무음을 받는다 (Chrome)
    sink.autoplay = true
    // iOS Safari 전용 속성이라 HTMLAudioElement 타입에 없다. 있어야 인라인으로 재생된다.
    sink.setAttribute('playsinline', '')
    // DOM 에 붙이지 않으면 일부 브라우저가 요소를 수거한다. 보이지 않게 붙인다.
    sink.style.display = 'none'
    document.body.append(sink)
    void sink.play().catch(() => {
      /* 자동재생 거절 — 소리는 WebAudio 가 낸다 */
    })
    this.sink = sink

    const context = peekAudioContext() ?? ensureAudioContext()
    void context.resume()

    const source = context.createMediaStreamSource(stream)
    const analyser = new AnalyserNode(context, { fftSize: 512, smoothingTimeConstant: 0 })
    const gain = context.createGain()

    source.connect(analyser)
    analyser.connect(gain)
    gain.connect(context.destination)

    this.source = source
    this.analyser = analyser
    this.gain = gain
  }

  /** 음소거 토글은 Gain 으로 한다 — 트랙을 끄면 Analyser 도 같이 멎어 입이 안 움직인다. */
  setMuted(muted: boolean): void {
    if (this.gain) this.gain.gain.value = muted ? 0 : 1
  }

  /* ----------------------------- 조각들 ---------------------------- */

  private async fetchConfig(): Promise<GatewayConfig> {
    const response = await fetch(`${GATEWAY_BASE_URL}/api/config`)
    if (!response.ok) throw new Error('게이트웨이 설정을 받지 못했습니다.')
    return (await response.json()) as GatewayConfig
  }

  private async openSession(sdp: string): Promise<GatewaySessionAnswer> {
    const response = await fetch(`${GATEWAY_BASE_URL}/api/session`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ sdp, type: 'offer', client_id: this.clientId }),
    })
    if (!response.ok) throw new Error('세션을 열지 못했습니다.')
    const answer = (await response.json()) as GatewaySessionAnswer
    if (!answer.sdp || !answer.session_id) throw new Error('answer 형식 오류')
    return answer
  }

  /**
   * 다리에 회선을 알려 준다. 이게 없으면 서버가 어디로 발화를 쏠지 모른다 —
   * 게이트웨이의 세션 목록에는 client_id 가 실리지 않기 때문이다.
   */
  private async registerWithBridge(sessionId: string, instanceUrl: string): Promise<void> {
    const response = await fetch(`${BRIDGE_BASE_URL}/session`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        client_id: this.clientId,
        session_id: sessionId,
        instance_url: instanceUrl,
      }),
    })
    if (!response.ok) throw new Error('다리 등록에 실패했습니다.')
  }

  /* ----------------------------- 닫기 ----------------------------- */

  /**
   * 정리. 만든 쪽이 해제까지 책임진다.
   *
   * DELETE 는 best-effort 다 — 안 보내도 서버가 결국 정리하지만, 보내면 인스턴스가
   * 즉시 풀린다. 탭을 닫는 경우에는 `keepalive` 로 보낸다(일반 fetch 는 언로드 중에 죽는다).
   */
  close(options: { keepalive?: boolean } = {}): void {
    if (this.closed) return
    this.closed = true
    // 진행 중이던 connect 시도가 있으면 다음 await 에서 스스로 접게 한다.
    this.generation++

    const sessionId = this.sessionId
    if (sessionId) {
      void fetch(`${GATEWAY_BASE_URL}/api/session/${sessionId}`, {
        method: 'DELETE',
        keepalive: options.keepalive ?? false,
      }).catch(() => {
        /* 이미 닫힌 세션이면 그만이다 */
      })
    }

    this.teardown()
    this.setState('closed')
  }

  private teardown(): void {
    this.sessionId = null

    try {
      this.source?.disconnect()
      this.analyser?.disconnect()
      this.gain?.disconnect()
    } catch {
      /* 이미 끊긴 노드 */
    }
    this.source = null
    this.analyser = null
    this.gain = null

    if (this.sink) {
      this.sink.pause()
      this.sink.srcObject = null
      this.sink.remove()
      this.sink = null
    }

    if (this.pc) {
      this.pc.ontrack = null
      this.pc.onconnectionstatechange = null
      this.pc.close()
      this.pc = null
    }
  }
}

/* --------------------------- 다리 호출들 --------------------------- */

/**
 * 문장 하나를 발화로 접수시킨다.
 *
 * 문장마다 따로 보내는 이유는 발화 경계가 있어야 그 단위로 재전송·순서 보장·취소가
 * 서기 때문이다(voice-service 문서: "한 이벤트 = 한 발화"). 오디오를 여기서
 * 기다리지 않는다 — 소리는 WebRTC 로 따로 흘러 들어온다.
 *
 * - pull(기본): voice-service 의 delivery REST 에 직접 접수한다. 202 가 정상이고,
 *   404 는 통역표에 이 client_id 가 없다는 뜻이다(게이트웨이 하트비트 지연 포함).
 *   Authorization 은 dev proxy 가 주입하므로 여기서는 붙이지 않는다.
 * - bridge: iOS 원본 방식 — audio-bridge /speak 가 접수와 cue 를 대신한다.
 */
export async function speakSentence(clientId: string, text: string): Promise<void> {
  if (text.trim().length === 0) return
  try {
    if (TTS_DELIVERY === 'pull') {
      await fetch(
        `${VOICE_BASE_URL}/api/v1/tts/delivery/clients/${encodeURIComponent(clientId)}/utterances`,
        {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify({ text, set: VOICE_SET }),
        },
      )
      return
    }
    await fetch(`${BRIDGE_BASE_URL}/speak`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ client_id: clientId, text, voice_set: VOICE_SET }),
    })
  } catch {
    /* 발화 실패는 자막으로 대체된다 */
  }
}

/** 다리가 아는 "소리가 얼마나 남았는지"(초). 모르면 null. */
export async function fetchRemainingSpeech(clientId: string): Promise<number | null> {
  try {
    const response = await fetch(`${BRIDGE_BASE_URL}/speech/${clientId}`)
    if (!response.ok) return null
    const payload = (await response.json()) as { remaining?: number }
    return typeof payload.remaining === 'number' ? payload.remaining : null
  } catch {
    return null
  }
}
