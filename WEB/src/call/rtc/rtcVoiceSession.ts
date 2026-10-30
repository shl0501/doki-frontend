import { GATEWAY_BASE_URL } from '../../config/env'
import { GATEWAY_BUSY_TIMEOUT_MS, GATEWAY_FLUSH_TIMEOUT_MS } from '../../config/constants'
import type { GatewayConfig, GatewaySessionAnswer } from '../../api/types'
import { voiceReconnectDelayMs } from '../../domain/retryBackoff'
import { ensureAudioContext, peekAudioContext } from './audioContext'

/**
 * 통화 음성을 WebRTC 로 주고받는 회선. iOS `RtcVoiceSession.swift` 이식.
 *
 * 세션은 **앱이 연다** — 게이트웨이가 offer 를 만들 수 없어서다(WebRTC 는 부르는 쪽이
 * offer 를 낸다). 대신 무엇을 말할지는 서버가 정한다. 앱은 회선만 열어 두고 기다린다.
 *
 * 순서:
 *   1. `GET /gateway/api/config`   어느 인스턴스에 붙고 어떤 ICE 를 쓸지 배정받는다(입구)
 *   2. `POST <instance_url>/api/session` offer 를 보내고 answer 와 session_id 를 받는다
 *
 * 세션 범위 호출(session 열기·flush·busy 폴링·DELETE)은 배정받은 **소유 박스**(`instance_url`,
 * `gwN.<domain>`)로 곧장 간다 — 박스가 둘 이상이면 입구(`/gateway`)의 라운드로빈이 세션 없는
 * 박스로 뒤 호출을 보낸다. 게이트웨이가 그 출처를 CORS 로 허용한다(`--cors-origin`). 박스가
 * 드레이닝(배포)이면 session 열기가 503 이라 배정을 한 번 다시 받는다.
 *
 * 발화 접수는 서버 사슬(api → chat-svc → voice-svc, 내부망)이 한다 — 앱은 대화 턴에
 * `tts_client_id` 만 싣는다. 게이트웨이가 offer 의 client_id 로 통역표를 Redis 에 게시하고
 * voice-service 가 읽는다. 오디오 다리(`/bridge`)는 iOS 0f4b819 와 함께 걷어냈다.
 * 남은 발화 판단(`isBusy`)과 끼어들기(`flush`)도 게이트웨이가 원래 갖고 있던 창구를 쓴다.
 *
 * ### 브라우저 특유의 함정 (streaming-gateway/eval/web/js/session.js 에서 검증)
 * Chrome 은 원격 스트림이 **HTMLMediaElement 에 붙어 있지 않으면**
 * `createMediaStreamSource` 가 무음을 낸다. 그래서 `<audio muted>` 에 붙여 두고,
 * 실제 소리는 WebAudio 그래프가 낸다. `muted` 를 빼면 소리가 두 번 난다.
 *
 * ### 옵저버 패턴
 * 화면은 `subscribe` 로 상태 변화만 받는다. `pc`·`AudioContext` 같은 내부는 노출하지
 * 않는다 — 화면이 그걸 직접 만지면 정리 책임이 두 곳으로 갈라진다.
 *
 * ### 회선이 죽으면 스스로 다시 붙는다 (iOS d7b116f)
 * 회선이 끊겨도 상태만 바뀌고 아무도 반응하지 않던 때가 있었다 — 죽은 채 다섯 턴을 대화하는 동안
 * 소리만 조용히 사라졌다. 게이트웨이는 세션을 1분 유예로 잡아 두므로, 그 안에 같은 `clientId` 로
 * 다시 붙으면 서버 쪽 발화 경로가 그대로 이어진다. `connectionState` 가 `failed`/`closed` 일 때만
 * 회선을 걷고 1·2·4·8초 백오프로 다시 연다. `disconnected` 는 건드리지 않는다 — ICE 가 스스로
 * 복구하기도 해서, 잠깐의 출렁임에 회선을 갈아엎으면 오히려 끊김이 길어진다. 사용자가 나간
 * `close()` 는 재연결을 막는다. 백오프 구간의 턴은 mp3 폴백으로 간다(웹만).
 */
export type RtcState = 'idle' | 'connecting' | 'connected' | 'failed' | 'closed'

/** 배정받은 박스가 드레이닝 중(배포) — `POST /api/session` 503. 배정을 다시 받으면 된다. */
class GatewayDrainingError extends Error {
  constructor() {
    super('게이트웨이가 드레이닝 중입니다.')
    this.name = 'GatewayDrainingError'
  }
}

/**
 * 세션 범위 호출의 base. 배정 응답의 `instance_url`(소유 박스)이 페이지와 같은 스킴이면 그 출처로
 * 곧장 가고, 없거나 스킴이 다르면(https 페이지에서 http 박스는 mixed content) 입구(`/gateway`)로
 * 간다 — 입구는 박스가 하나일 때와 로컬 dev proxy 에서 지금처럼 동작한다.
 */
export function sessionBaseFor(instanceUrl: string | null | undefined): string {
  if (!instanceUrl) return GATEWAY_BASE_URL
  try {
    const url = new URL(instanceUrl)
    if (url.protocol !== window.location.protocol) return GATEWAY_BASE_URL
    return `${url.origin}${url.pathname.replace(/\/+$/, '')}`
  } catch {
    return GATEWAY_BASE_URL
  }
}

type Listener = (state: RtcState) => void

/** iOS `waitForGathering`: 후보가 하나라도 모이면 0.5초 여유만 주고 진행. 상한 5초. */
const GATHER_FIRST_CANDIDATE_GRACE_MS = 500
const GATHER_MAX_MS = 5000

/**
 * relay 전용 연결에서는 게이트웨이 answer의 host/srflx 후보도 제거한다.
 *
 * 운영 게이트웨이는 aiortc가 만든 `127.0.0.1 typ host`와 TURN relay를 함께
 * 응답한다. 로컬 `iceTransportPolicy: relay`는 **우리 후보**만 제한하므로 Chrome은
 * 원격 127 후보에도 TURN CreatePermission을 시도하고, coturn의 loopback 차단에
 * 걸려 403을 남긴 뒤 후보를 버린다. 정상 relay 후보는 따로 있어 통화는 붙지만,
 * 불필요한 실패·지연·오류 로그가 생긴다. 서버가 relay 전용이라고 명시한 경우에는
 * 원격도 relay만 남기는 것이 같은 정책이다.
 */
function relayOnlyRemoteSdp(sdp: string): string {
  return sdp
    .split(/\r?\n/)
    .filter((line) => !line.startsWith('a=candidate:') || /\styp\s+relay(?:\s|$)/.test(line))
    .join('\r\n')
}

export class RtcVoiceSession {
  /**
   * 이 회선을 가리키는 이름. **세션보다 오래 산다** —
   * 망이 끊겨 세션이 갈려도 서버는 이 값으로 같은 사용자를 찾는다.
   */
  readonly clientId: string

  private state: RtcState = 'idle'
  private listeners = new Set<Listener>()

  private pc: RTCPeerConnection | null = null
  private currentSessionId: string | null = null
  /** currentSessionId 를 소유한 박스의 base. 세션 범위 호출은 전부 여기로. */
  private currentSessionBase: string = GATEWAY_BASE_URL
  /** 배정받은 박스가 드레이닝이라 배정을 다시 받은 적이 있는가 — 한 연결 시도당 한 번만. */
  private retriedAfterDraining = false
  private remoteStream: MediaStream | null = null
  private muted = false
  /**
   * 사용자가 끈 스피커. 끼어들기용 `muted` 와 **따로 둔다** — 같은 깃발을 쓰면
   * 새 턴의 `accepted → setMuted(false)` 가 꺼 둔 스피커를 되살린다.
   */
  private speakerEnabled = true

  /** Chrome 무음 방지용. 실제 소리는 WebAudio 가 낸다. */
  private sink: HTMLAudioElement | null = null
  private source: MediaStreamAudioSourceNode | null = null
  private analyser: AnalyserNode | null = null
  private gain: GainNode | null = null

  /**
   * 원본 마이크는 통화 내내 음량만 잰다. 서버로 가는 갈래는 Gain 0으로 닫아 두었다가
   * VoiceGate가 실제 발화 구간을 열 때만 1로 올린다. 같은 트랙 자체를 꺼 버리면
   * Analyser도 무음이 되어 "소리가 나야 문을 여는" 판정과 교착되기 때문이다.
   */
  private microphoneStream: MediaStream | null = null
  private microphoneSource: MediaStreamAudioSourceNode | null = null
  private microphoneAnalyser: AnalyserNode | null = null
  private microphoneGain: GainNode | null = null
  private microphoneDestination: MediaStreamAudioDestinationNode | null = null
  private microphoneSetup: Promise<void> | null = null
  private microphoneFailure: string | null = null
  private dictating = false

  /** 게이트웨이 STT 제어와 인식 결과가 오가는 채널. */
  private ctrlChannel: RTCDataChannel | null = null
  onTranscript: ((text: string, final: boolean, review: boolean) => void) | null = null
  /** 키(`call.mic.*`) 또는 서버 asr_error 문장 — 화면은 `displayText` 로 키만 번역한다. */
  onMicrophoneError: ((message: string | null) => void) | null = null

  /** 사용자가 나갔다(close). 회선이 죽은 것(teardown)과 가른다 — 이게 서 있으면 재연결하지 않는다. */
  private closedByUser = false

  private reconnecting = false
  private reconnectAttempts = 0
  private reconnectTimer: number | null = null

  /**
   * connect 시도의 세대. close() 나 새 connect() 가 올리면 진행 중이던 시도는
   * 다음 await 에서 스스로 접고 뒷정리한다(서버 세션 DELETE·로컬 pc close).
   * React StrictMode 가 이펙트를 setup→cleanup→setup 으로 재생해도, 이 덕에
   * 첫 시도가 세션을 흘리지 않고 두 번째 setup 의 connect 가 정상 연결된다.
   */
  private generation = 0

  private asrLanguage: string | null = null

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

  /** 게이트웨이가 발급한 세션 id. 끼어들기(`/flush`)·busy 폴링이 쓴다. 연결 전에는 null. */
  get sessionId(): string | null {
    return this.currentSessionId
  }

  /** speechActivity 가 RMS 를 읽는 노드. 연결 전에는 null 이다. */
  get analyserNode(): AnalyserNode | null {
    return this.analyser
  }

  /** VoiceGate가 사용자의 RMS를 읽는 노드. 원격 캐릭터 음성 analyser와 별개다. */
  get microphoneAnalyserNode(): AnalyserNode | null {
    return this.microphoneAnalyser
  }

  get hasMicrophone(): boolean {
    return this.microphoneDestination !== null
  }

  get microphoneError(): string | null {
    return this.microphoneFailure
  }

  /**
   * 사용자가 '마이크 켜기'를 눌렀다. 권한을 다시 묻고, 얻으면 마이크를 실어 다시 연결한다.
   *
   * 처음 연결은 권한이 없어서 수신 전용으로 열렸다 — 송신 트랙을 실으려면 다시 협상해야 하므로
   * 재연결과 같은 길(teardown → connect)로 새로 연다. 브라우저가 이미 '차단'으로 기억하고 있으면
   * 권한 창 없이 다시 실패한다. 그때 false 를 돌려주고 화면이 사이트 설정 안내를 띄운다.
   */
  async retryMicrophone(): Promise<boolean> {
    if (this.hasMicrophone) return true
    if (this.closedByUser) return false
    await this.prepareMicrophone(() => !this.closedByUser)
    if (!this.hasMicrophone || this.closedByUser) return false
    if (this.pc && this.state !== 'connecting') {
      this.cancelReconnect()
      this.teardown()
      await this.connect()
    }
    return this.hasMicrophone
  }

  /* ----------------------------- 열기 ----------------------------- */

  async connect(): Promise<void> {
    if (this.pc) return
    // 밖에서 먼저 열러 왔으면(마운트 effect·restart) 예약된 재연결은 물린다 — 그 시도를 걷지 않게.
    this.cancelReconnect()
    // close() 뒤에도 같은 인스턴스로 다시 열 수 있어야 한다 — 한 번 닫혔다고 영구
    // 폐기하면 StrictMode 재생(setup→cleanup→setup)의 두 번째 connect 가 영영 무시된다.
    this.closedByUser = false
    const gen = ++this.generation
    const alive = () => !this.closedByUser && this.generation === gen
    this.setState('connecting')

    let pc: RTCPeerConnection | null = null
    let openedSessionId: string | null = null
    let sessionBase = GATEWAY_BASE_URL
    try {
      const [config] = await Promise.all([this.fetchConfig(), this.prepareMicrophone(alive)])
      if (!alive()) return
      sessionBase = sessionBaseFor(config.instance_url)

      pc = new RTCPeerConnection({
        iceServers: (config.ice_servers ?? []).map((server) => ({
          urls: server.urls,
          username: server.username ?? undefined,
          credential: server.credential ?? undefined,
        })),
        iceTransportPolicy: config.force_relay ? 'relay' : 'all',
      })
      this.pc = pc

      // 마이크를 쓸 수 있으면 iOS와 같이 양방향으로 연다. 권한 거절·장치 없음은
      // 수신 전용으로 내려가므로 텍스트 통화와 캐릭터 음성까지 막지는 않는다.
      const microphoneTrack = this.microphoneDestination?.stream.getAudioTracks()[0] ?? null
      if (microphoneTrack) pc.addTransceiver(microphoneTrack, { direction: 'sendrecv' })
      else pc.addTransceiver('audio', { direction: 'recvonly' })

      // 게이트웨이는 라벨 `ctrl`만 받는다. asr_start/asr_stop을 보내고 partial/final
      // 받아쓰기를 같은 채널로 돌려받는다.
      const ctrl = pc.createDataChannel('ctrl', { ordered: true })
      ctrl.onopen = () => {
        if (alive() && this.dictating) this.sendCtrl(this.asrStartPayload())
      }
      ctrl.onmessage = (event) => this.receiveCtrl(event.data)
      this.ctrlChannel = ctrl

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
            this.reconnectAttempts = 0
            this.retriedAfterDraining = false
            this.setState('connected')
            break
          case 'failed':
            this.setState('failed')
            this.scheduleReconnect()
            break
          case 'closed':
            this.setState('closed')
            this.scheduleReconnect()
            break
          // 'disconnected' 는 방치한다 — ICE 자가복구 여지. 상태도 바꾸지 않는다(isConnected 가 흔들리면
          // 다음 턴이 괜히 mp3 로 빠진다). 정말 죽으면 곧 failed 가 온다.
          default:
            break
        }
      }

      const offer = await pc.createOffer()
      await pc.setLocalDescription(offer)
      // 후보를 다 모은 뒤 한 번에 보낸다(비-trickle). 게이트웨이(aiortc)가 그 형태를 받는다.
      await this.waitForGathering(pc)
      if (!alive()) return

      const answer = await this.openSession(
        pc.localDescription?.sdp ?? offer.sdp ?? '',
        sessionBase,
      )
      openedSessionId = answer.session_id
      if (!alive()) return

      this.currentSessionId = answer.session_id
      this.currentSessionBase = sessionBase
      await pc.setRemoteDescription({
        type: 'answer',
        sdp: config.force_relay ? relayOnlyRemoteSdp(answer.sdp) : answer.sdp,
      })
    } catch (error) {
      // 배정받은 박스가 그 사이 드레이닝(배포)에 들어갔다 — 배정을 한 번 다시 받는다. ICE 도 박스에
      // 묶여 있어(coturn 동거) pc 를 새로 만들어야 하므로 시도 전체를 다시 한다. 두 번째도 503 이면 실패.
      if (error instanceof GatewayDrainingError && alive() && !this.retriedAfterDraining) {
        this.retriedAfterDraining = true
        this.teardown()
        return this.connect()
      }
      // 첫 연결 실패는 여기서 끝난다(iOS 동일) — 회선이 한 번 붙은 뒤의 failed/closed 만 상태
      // 핸들러가 scheduleReconnect 로 잇는다. 재연결 시도 자체의 실패는 scheduleReconnect 가 본다.
      // 회선만 걷는다(teardown) — close 가 아니다. 다음 턴이 mp3 폴백으로 간다.
      if (alive()) {
        this.setState('failed')
        this.teardown()
      }
    } finally {
      if (!alive()) {
        // 버려진 시도의 뒷정리 — 서버 세션과 로컬 pc 를 흘리지 않는다.
        if (openedSessionId && this.currentSessionId !== openedSessionId) {
          void fetch(`${sessionBase}/api/session/${openedSessionId}`, {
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

  /* ----------------------------- 재연결 ---------------------------- */

  /**
   * 회선이 죽은 자리에서 다시 연다. 1→2→4초, 상한 8초 — 유예가 60초라 서두를 것 없고,
   * 너무 촘촘하면 죽은 네트워크에 요청만 쌓인다.
   */
  private scheduleReconnect(): void {
    if (this.reconnecting || this.closedByUser) return
    this.reconnecting = true
    this.reconnectAttempts += 1
    const delay = voiceReconnectDelayMs(this.reconnectAttempts)
    this.reconnectTimer = window.setTimeout(() => {
      this.reconnectTimer = null
      this.reconnecting = false
      if (this.closedByUser) return
      // 누군가(마운트 effect·restart) 이미 새로 열고 있으면 그 시도를 걷지 않는다.
      if (this.state === 'connecting') return
      this.teardown()
      void this.connect().then(() => {
        // connect 는 setRemoteDescription 까지만 기다린다. 거기서 던졌으면 catch 가 failed+teardown 을
        // 했고 상태 핸들러는 안 탄다 — 여기서 다시 건다. ICE 단계 실패는 onconnectionstatechange 가 건다.
        if (this.state === 'failed' && !this.closedByUser) this.scheduleReconnect()
      })
    }, delay)
  }

  private cancelReconnect(): void {
    if (this.reconnectTimer !== null) {
      window.clearTimeout(this.reconnectTimer)
      this.reconnectTimer = null
    }
    this.reconnecting = false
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

  /* ------------------------- 마이크 · 받아쓰기 ------------------------- */

  /**
   * 원본 마이크에서 판정용 Analyser와 송신용 MediaStreamDestination을 만든다.
   * 실패를 던지지 않는다. 마이크 없이도 기존 텍스트 통화는 열려야 한다.
   */
  private async prepareMicrophone(alive: () => boolean): Promise<void> {
    if (this.hasMicrophone) return
    if (this.microphoneSetup) return this.microphoneSetup

    this.microphoneSetup = (async () => {
      if (!navigator.mediaDevices?.getUserMedia) {
        this.reportMicrophoneError('call.mic.unsupported')
        return
      }

      let stream: MediaStream | null = null
      try {
        stream = await navigator.mediaDevices.getUserMedia({
          audio: {
            echoCancellation: true,
            noiseSuppression: true,
            autoGainControl: true,
          },
          video: false,
        })
        // 기다리는 동안 화면을 나갔다면 새로 얻은 장치를 즉시 돌려준다.
        if (!alive()) {
          for (const track of stream.getTracks()) track.stop()
          return
        }

        const context = peekAudioContext() ?? ensureAudioContext()
        void context.resume()
        const source = context.createMediaStreamSource(stream)
        const analyser = new AnalyserNode(context, { fftSize: 512, smoothingTimeConstant: 0 })
        const gain = context.createGain()
        const destination = context.createMediaStreamDestination()
        gain.gain.value = this.dictating ? 1 : 0
        source.connect(analyser)
        source.connect(gain)
        gain.connect(destination)

        this.microphoneStream = stream
        this.microphoneSource = source
        this.microphoneAnalyser = analyser
        this.microphoneGain = gain
        this.microphoneDestination = destination
        this.reportMicrophoneError(null)
      } catch (error) {
        for (const track of stream?.getTracks() ?? []) track.stop()
        const message =
          error instanceof DOMException && (error.name === 'NotAllowedError' || error.name === 'SecurityError')
            ? 'call.mic.permissionDenied'
            : 'call.mic.openFailed'
        this.reportMicrophoneError(message)
      }
    })().finally(() => {
      this.microphoneSetup = null
    })

    return this.microphoneSetup
  }

  /**
   * 받아쓰기 언어 — 이 통화의 대화 언어(계정 content_locale). `asr_start` 마다 실어 보낸다.
   * 게이트웨이의 자동 감지는 "응", "진짜?" 같은 짧은 한국말을 영어·일본어·힌디어로 받아썼다.
   * 대화 언어는 이미 정해져 있으니 알려 주면 추측할 필요가 없다. null 이면 보내지 않는다(자동 감지).
   */
  setAsrLanguage(language: string | null): void {
    this.asrLanguage = language
  }

  /** VoiceGate가 판정한 실제 발화 구간만 서버 STT에 연다. */
  setDictating(on: boolean): void {
    if (on && !this.hasMicrophone) return
    this.dictating = on
    const gain = this.microphoneGain
    if (gain) gain.gain.setValueAtTime(on ? 1 : 0, gain.context.currentTime)
    this.sendCtrl(on ? this.asrStartPayload() : { event: 'asr_stop' })
  }

  private asrStartPayload(): { event: 'asr_start'; language?: string } {
    return this.asrLanguage ? { event: 'asr_start', language: this.asrLanguage } : { event: 'asr_start' }
  }

  private sendCtrl(payload: { event: 'asr_start' | 'asr_stop'; language?: string }): void {
    if (this.ctrlChannel?.readyState !== 'open') return
    this.ctrlChannel.send(JSON.stringify(payload))
  }

  private receiveCtrl(data: string | ArrayBuffer | Blob): void {
    if (typeof data === 'string') {
      this.parseCtrl(data)
      return
    }
    if (data instanceof Blob) {
      void data.text().then((text) => this.parseCtrl(text))
      return
    }
    this.parseCtrl(new TextDecoder().decode(data))
  }

  private parseCtrl(raw: string): void {
    let payload: { event?: string; text?: string; final?: boolean; review?: boolean; message?: string }
    try {
      payload = JSON.parse(raw) as typeof payload
    } catch {
      return
    }
    if (payload.event === 'asr') {
      this.onTranscript?.(payload.text ?? '', payload.final === true, payload.review === true)
    } else if (payload.event === 'asr_error') {
      this.reportMicrophoneError(payload.message?.trim() || 'call.mic.notRecognized')
    }
  }

  private reportMicrophoneError(message: string | null): void {
    this.microphoneFailure = message
    this.onMicrophoneError?.(message)
  }

  /**
   * 원격 오디오를 붙인다.
   *
   * `<audio muted>` 는 Chrome 함정 회피용이고, 실제 가청 경로는
   * MediaStreamSource → Analyser → Gain → destination 이다.
   * Analyser 를 중간에 두는 이유는 speechActivity 가 **실제로 나가는 소리**를 재기
   * 위해서다 — iOS 는 글자 수로 추정했지만 브라우저는 잴 수 있다.
   *
   * **이 그래프 배선(wire/statechange 재배선)은 손대지 않는다** — 여기가 무음 회귀의 유일한 원천이다.
   */
  private attachAudio(stream: MediaStream): void {
    this.remoteStream = stream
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

    // 그래프 배선을 함수로 두는 이유: suspended 상태에서 만든
    // MediaStreamAudioSourceNode는 resume 뒤에도 무음으로 남는 크롬 함정이 있다.
    // 컨텍스트가 실제로 깨어난 시점에 소스부터 다시 만든다.
    const wire = () => {
      this.source?.disconnect()
      this.analyser?.disconnect()
      this.gain?.disconnect()
      const source = context.createMediaStreamSource(stream)
      const analyser = new AnalyserNode(context, { fftSize: 512, smoothingTimeConstant: 0 })
      const gain = context.createGain()
      source.connect(analyser)
      analyser.connect(gain)
      gain.connect(context.destination)
      this.source = source
      this.analyser = analyser
      this.gain = gain
      this.applyGain()
    }
    wire()

    if (context.state !== 'running') {
      // 자동재생 정책에 걸려 잠들어 있다. 다음 사용자 입력에서 깨우고(resume은
      // 제스처 안에서만 확실히 통한다), 깨어나면 소스를 새로 배선한다.
      const kick = () => {
        void context.resume()
      }
      document.addEventListener('pointerdown', kick, { once: true })
      context.addEventListener(
        'statechange',
        () => {
          if (context.state === 'running') wire()
        },
        { once: true },
      )
    }
  }

  /** 두 깃발(끼어들기 muted · 사용자 스피커)을 하나의 Gain 값으로 접는다. */
  private applyGain(): void {
    if (this.gain) this.gain.gain.value = !this.muted && this.speakerEnabled ? 1 : 0
  }

  /**
   * 음소거. 장식용 마이크 토글과 **끼어들기**가 쓴다.
   *
   * Gain 을 0 으로 내리고 **수신 트랙도 끈다**(iOS `setMuted` 는 트랙을 끈다). 트랙을 끄면
   * Analyser 도 같이 멎어 `speech.isSpeaking` 이 즉시 false 가 된다 — 끼어들 때 그게 필요하다.
   * 되돌리지 않으면 그 통화가 통째로 무음이 되므로, 새 턴이 `accepted` 되는 순간 반드시 `setMuted(false)`.
   *
   * 사용자가 끈 스피커(`setSpeakerEnabled`)는 **여기와 별개인 Gain 전용 깃발**이다 —
   * `setMuted(false)` 가 그걸 켜지 않으므로 위의 규칙을 그대로 지켜도 된다.
   */
  setMuted(muted: boolean): void {
    this.muted = muted
    this.applyGain()
    for (const track of this.remoteStream?.getAudioTracks() ?? []) track.enabled = !muted
  }

  /**
   * 사용자가 끈 스피커. Gain 만 내린다 — 트랙은 살려 둔다(발화 감지·클립 컷 타이밍이 Analyser 를 본다).
   * 소리를 아예 만들지 않게 하는 것은 화면 몫이다(`tts_client_id` 를 안 싣는다).
   */
  setSpeakerEnabled(on: boolean): void {
    this.speakerEnabled = on
    this.applyGain()
  }

  get isSpeakerEnabled(): boolean {
    return this.speakerEnabled
  }

  /**
   * 끼어들기 — 게이트웨이가 재생 중인 발화와 대기열을 버린다(barge-in).
   * 받는 쪽에서 트랙만 끄면 소리는 계속 흘러와서, 다시 켜는 순간 남은 꼬리가 그대로 이어진다.
   * 보내는 쪽에서 버려야 끊긴다. best-effort — 실패해도 통화는 계속된다.
   */
  async flush(): Promise<void> {
    const sessionId = this.currentSessionId
    if (!sessionId) return
    const controller = new AbortController()
    const timer = window.setTimeout(() => controller.abort(), GATEWAY_FLUSH_TIMEOUT_MS)
    try {
      await fetch(`${this.currentSessionBase}/api/session/${sessionId}/flush`, { method: 'POST', signal: controller.signal })
    } catch {
      /* 이미 닫혔거나 늦었다 */
    } finally {
      window.clearTimeout(timer)
    }
  }

  /**
   * 게이트웨이가 아는 "지금 말하고 있는가"(iOS `pollRemaining`).
   * 게이트웨이는 **말하는 중인지와 대기열 길이**만 안다 — 말하기 영상을 언제 끊을지는 그것으로 충분하다.
   * 연결 전·실패·타임아웃이면 null(모른다).
   */
  async isBusy(): Promise<boolean | null> {
    const sessionId = this.currentSessionId
    if (!this.isConnected || !sessionId) return null
    const controller = new AbortController()
    const timer = window.setTimeout(() => controller.abort(), GATEWAY_BUSY_TIMEOUT_MS)
    try {
      // 소유 박스의 목록만 내 세션을 안다(프로세스 로컬) — 입구로 보내면 다른 박스가 답할 수 있다.
      const response = await fetch(`${this.currentSessionBase}/api/sessions`, { signal: controller.signal })
      if (!response.ok) return null
      const payload = (await response.json()) as { sessions?: { session_id?: string; busy?: boolean; queue_len?: number }[] }
      const mine = payload.sessions?.find((row) => row.session_id === sessionId)
      if (!mine) return null
      return mine.busy === true || (mine.queue_len ?? 0) > 0
    } catch {
      return null
    } finally {
      window.clearTimeout(timer)
    }
  }

  /* ----------------------------- 조각들 ---------------------------- */

  private async fetchConfig(): Promise<GatewayConfig> {
    const response = await fetch(`${GATEWAY_BASE_URL}/api/config`)
    if (!response.ok) throw new Error('게이트웨이 설정을 받지 못했습니다.')
    return (await response.json()) as GatewayConfig
  }

  private async openSession(sdp: string, base: string): Promise<GatewaySessionAnswer> {
    const response = await fetch(`${base}/api/session`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        sdp,
        type: 'offer',
        client_id: this.clientId,
        options: { prebuffer_ms: 400 },
      }),
    })
    if (response.status === 503) throw new GatewayDrainingError()
    if (!response.ok) throw new Error('세션을 열지 못했습니다.')
    const answer = (await response.json()) as GatewaySessionAnswer
    if (!answer.sdp || !answer.session_id) throw new Error('answer 형식 오류')
    return answer
  }

  /* ----------------------------- 닫기 ----------------------------- */

  /**
   * 정리. 만든 쪽이 해제까지 책임진다.
   *
   * DELETE 는 best-effort 다 — 안 보내도 서버가 결국 정리하지만, 보내면 인스턴스가
   * 즉시 풀린다. 탭을 닫는 경우에는 `keepalive` 로 보낸다(일반 fetch 는 언로드 중에 죽는다).
   */
  close(options: { keepalive?: boolean } = {}): void {
    if (this.closedByUser) return
    if (this.dictating) this.setDictating(false)
    this.closedByUser = true
    // 예약된 재연결을 물리고, 진행 중이던 connect 시도는 다음 await 에서 스스로 접게 한다.
    this.cancelReconnect()
    this.reconnectAttempts = 0
    this.generation++

    const sessionId = this.currentSessionId
    if (sessionId) {
      void fetch(`${this.currentSessionBase}/api/session/${sessionId}`, {
        method: 'DELETE',
        keepalive: options.keepalive ?? false,
      }).catch(() => {
        /* 이미 닫힌 세션이면 그만이다 */
      })
    }

    this.teardown()
    this.releaseMicrophone()
    this.setState('closed')
  }

  /**
   * 회선만 걷는다 — 사용자 이탈 표시는 남기지 않는다(iOS teardown). 서버 세션은 DELETE 하지 않는다:
   * 게이트웨이 유예 안에 같은 clientId 로 다시 붙어야 발화 경로가 이어진다. 사용자가 나가는 `close()`
   * 는 DELETE 를 보낸 뒤 이걸 부른다.
   */
  private teardown(): void {
    this.currentSessionId = null
    this.remoteStream = null
    this.dictating = false
    if (this.microphoneGain) this.microphoneGain.gain.value = 0

    if (this.ctrlChannel) {
      this.ctrlChannel.onopen = null
      this.ctrlChannel.onmessage = null
      this.ctrlChannel.close()
      this.ctrlChannel = null
    }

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

  /** 사용자가 통화를 나갈 때만 장치까지 반납한다. 재연결 teardown은 이 경로를 타지 않는다. */
  private releaseMicrophone(): void {
    try {
      this.microphoneSource?.disconnect()
      this.microphoneAnalyser?.disconnect()
      this.microphoneGain?.disconnect()
      this.microphoneDestination?.disconnect()
    } catch {
      /* 이미 닫힌 AudioContext */
    }
    for (const track of this.microphoneStream?.getTracks() ?? []) track.stop()
    for (const track of this.microphoneDestination?.stream.getTracks() ?? []) track.stop()
    this.microphoneStream = null
    this.microphoneSource = null
    this.microphoneAnalyser = null
    this.microphoneGain = null
    this.microphoneDestination = null
    this.microphoneSetup = null
  }
}
