package com.dokilabs.android.call

import android.content.Context
import android.media.AudioManager
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withTimeoutOrNull
import org.webrtc.AudioTrack
import org.webrtc.DefaultVideoDecoderFactory
import org.webrtc.DefaultVideoEncoderFactory
import org.webrtc.IceCandidate
import org.webrtc.MediaConstraints
import org.webrtc.MediaStream
import org.webrtc.PeerConnection
import org.webrtc.PeerConnectionFactory
import org.webrtc.RtpReceiver
import org.webrtc.RtpTransceiver
import org.webrtc.SdpObserver
import org.webrtc.SessionDescription
import org.webrtc.audio.JavaAudioDeviceModule
import java.util.UUID
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.coroutines.resume

/**
 * 통화 음성을 WebRTC 로 받는 회선. iOS `RtcVoiceSession.swift` / 웹 `rtcVoiceSession.ts` 이식.
 *
 * **받기 전용이다.** 트랜시버를 `RECV_ONLY` 하나만 달고 마이크를 잡지 않는다 — 그래서
 * RECORD_AUDIO 권한도, 권한 팝업도 없다. 사용자 발화는 텍스트로 대화 API 를 타고,
 * 캐릭터 목소리만 이 회선으로 내려온다.
 *
 * 세션은 **앱이 연다.** WebRTC 는 부르는 쪽이 offer 를 내야 하는데 게이트웨이는 그걸 만들 수
 * 없다. 대신 무엇을 말할지는 서버가 정하고, 앱은 회선만 열어 두고 기다린다.
 *
 * `clientId` 는 **세션보다 오래 산다.** 망이 끊겨 세션이 갈려도 서버는 이 값으로 같은
 * 사용자를 찾는다. 대화 턴에 `tts_client_id` 로 실어 보내면 서버 사슬(api → chat-svc →
 * voice-svc)이 이 회선으로 목소리를 흘려보낸다.
 */
class RtcVoiceSession(private val context: Context, private val scope: CoroutineScope) {

    enum class State { IDLE, CONNECTING, CONNECTED, FAILED, CLOSED }

    /** 이 회선의 이름. 대화 턴의 `tts_client_id` 가 된다. */
    val clientId: String = "and-${UUID.randomUUID()}"

    @Volatile
    var state: State = State.IDLE
        private set

    private val gateway = GatewayClient()
    private var factory: PeerConnectionFactory? = null
    private var pc: PeerConnection? = null
    private var sessionId: String? = null
    private var remoteAudio: AudioTrack? = null
    private val closedByUser = AtomicBoolean(false)

    private var onState: ((State) -> Unit)? = null

    fun observe(listener: (State) -> Unit) {
        onState = listener
        listener(state)
    }

    val isConnected: Boolean get() = state == State.CONNECTED

    private fun moveTo(next: State) {
        if (state == next) return
        state = next
        scope.launch(Dispatchers.Main) { onState?.invoke(next) }
    }

    /**
     * 회선을 연다.
     *
     * 1. `GET /api/config` 로 ICE 를 배정받고
     * 2. offer 를 만들어 `POST /api/session` 에 보내고
     * 3. 돌아온 answer 를 원격 기술로 앉힌다.
     *
     * ICE 후보 수집은 **다 기다리지 않는다.** 게이트웨이가 릴레이만 쓰므로(force_relay)
     * 후보가 하나만 모여도 통한다. 다 모으려다 5초를 버리느니 0.5초 여유만 주고 보낸다
     * (iOS `waitForGathering` 과 같은 규칙).
     */
    suspend fun connect(): Boolean {
        if (closedByUser.get()) return false
        moveTo(State.CONNECTING)

        val config = runCatching { gateway.fetchConfig() }.getOrNull()
        if (config == null) {
            moveTo(State.FAILED)
            return false
        }

        ensureFactory()
        val iceServers = config.iceServers.map { server ->
            PeerConnection.IceServer.builder(server.urls)
                .setUsername(server.username.orEmpty())
                .setPassword(server.credential.orEmpty())
                .createIceServer()
        }

        val rtcConfig = PeerConnection.RTCConfiguration(iceServers).apply {
            sdpSemantics = PeerConnection.SdpSemantics.UNIFIED_PLAN
            // 게이트웨이가 릴레이만 쓰라고 하면 따른다. host 후보를 섞으면 연결이 늦어진다.
            iceTransportsType =
                if (config.forceRelay) PeerConnection.IceTransportsType.RELAY
                else PeerConnection.IceTransportsType.ALL
            continualGatheringPolicy = PeerConnection.ContinualGatheringPolicy.GATHER_ONCE
        }

        val connection = factory?.createPeerConnection(rtcConfig, observer) ?: run {
            moveTo(State.FAILED)
            return false
        }
        pc = connection

        // 받기 전용 오디오 하나. 마이크는 잡지 않는다.
        connection.addTransceiver(
            org.webrtc.MediaStreamTrack.MediaType.MEDIA_TYPE_AUDIO,
            RtpTransceiver.RtpTransceiverInit(RtpTransceiver.RtpTransceiverDirection.RECV_ONLY),
        )

        val offer = createOffer(connection) ?: run {
            moveTo(State.FAILED)
            return false
        }
        setLocal(connection, offer)

        // 후보가 하나 모이면 0.5초만 더 기다린다. 상한 5초.
        awaitGathering(connection)

        val local = connection.localDescription ?: offer
        val answer = runCatching { gateway.openSession(local.description, clientId) }.getOrNull()
        if (answer == null) {
            moveTo(State.FAILED)
            return false
        }
        sessionId = answer.sessionId
        setRemote(connection, SessionDescription(SessionDescription.Type.ANSWER, answer.sdp))

        // 스피커로 내보낸다. 통화 모드로 두면 이어피스로 나가서 안 들린다는 신고가 된다.
        runCatching {
            val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
            audio.mode = AudioManager.MODE_NORMAL
            audio.isSpeakerphoneOn = true
        }
        return true
    }

    /** 캐릭터가 하던 말을 끊는다(사용자가 끼어들 때). */
    fun flush() {
        val id = sessionId ?: return
        scope.launch { gateway.flush(id) }
    }

    /** 지금 말하고 있는지. 립싱크 클립을 언제 멈출지 판단한다. */
    suspend fun isBusy(): Boolean = sessionId?.let { gateway.isBusy(it) } ?: false

    fun close() {
        if (!closedByUser.compareAndSet(false, true)) return
        val id = sessionId
        sessionId = null
        remoteAudio = null
        runCatching { pc?.close() }
        pc = null
        if (id != null) scope.launch { gateway.closeSession(id) }
        moveTo(State.CLOSED)
    }

    /* ------------------------------- 조각들 ------------------------------- */

    private fun ensureFactory() {
        if (factory != null) return
        PeerConnectionFactory.initialize(
            PeerConnectionFactory.InitializationOptions.builder(context)
                .createInitializationOptions(),
        )
        // 마이크를 안 쓰므로 입력은 꺼 둔다. 켜 두면 쓰지도 않을 녹음 장치를 붙잡는다.
        val audioModule = JavaAudioDeviceModule.builder(context)
            .setUseHardwareAcousticEchoCanceler(false)
            .setUseHardwareNoiseSuppressor(false)
            .createAudioDeviceModule()
        val eglBase = org.webrtc.EglBase.create()
        factory = PeerConnectionFactory.builder()
            .setAudioDeviceModule(audioModule)
            .setVideoEncoderFactory(DefaultVideoEncoderFactory(eglBase.eglBaseContext, true, true))
            .setVideoDecoderFactory(DefaultVideoDecoderFactory(eglBase.eglBaseContext))
            .createPeerConnectionFactory()
    }

    private suspend fun createOffer(connection: PeerConnection): SessionDescription? =
        suspendCancellableCoroutine { cont ->
            connection.createOffer(object : SdpObserver {
                override fun onCreateSuccess(sdp: SessionDescription) {
                    if (cont.isActive) cont.resume(sdp)
                }
                override fun onCreateFailure(error: String?) {
                    if (cont.isActive) cont.resume(null)
                }
                override fun onSetSuccess() {}
                override fun onSetFailure(error: String?) {}
            }, MediaConstraints())
        }

    private suspend fun setLocal(connection: PeerConnection, sdp: SessionDescription) =
        suspendCancellableCoroutine { cont ->
            connection.setLocalDescription(object : SdpObserver {
                override fun onSetSuccess() { if (cont.isActive) cont.resume(Unit) }
                override fun onSetFailure(error: String?) { if (cont.isActive) cont.resume(Unit) }
                override fun onCreateSuccess(sdp: SessionDescription?) {}
                override fun onCreateFailure(error: String?) {}
            }, sdp)
        }

    private suspend fun setRemote(connection: PeerConnection, sdp: SessionDescription) =
        suspendCancellableCoroutine { cont ->
            connection.setRemoteDescription(object : SdpObserver {
                override fun onSetSuccess() { if (cont.isActive) cont.resume(Unit) }
                override fun onSetFailure(error: String?) { if (cont.isActive) cont.resume(Unit) }
                override fun onCreateSuccess(sdp: SessionDescription?) {}
                override fun onCreateFailure(error: String?) {}
            }, sdp)
        }

    /** 후보가 하나 모이면 0.5초 여유만 주고 진행한다. 아무것도 안 모이면 최대 5초. */
    private suspend fun awaitGathering(connection: PeerConnection) {
        withTimeoutOrNull(GATHER_MAX_MS) {
            while (connection.iceGatheringState() != PeerConnection.IceGatheringState.COMPLETE) {
                if (sawCandidate) {
                    kotlinx.coroutines.delay(GATHER_GRACE_MS)
                    return@withTimeoutOrNull
                }
                kotlinx.coroutines.delay(50)
            }
        }
    }

    @Volatile
    private var sawCandidate = false

    private val observer = object : PeerConnection.Observer {
        override fun onIceCandidate(candidate: IceCandidate?) {
            sawCandidate = true
        }

        override fun onConnectionChange(newState: PeerConnection.PeerConnectionState?) {
            when (newState) {
                PeerConnection.PeerConnectionState.CONNECTED -> moveTo(State.CONNECTED)
                PeerConnection.PeerConnectionState.FAILED,
                PeerConnection.PeerConnectionState.CLOSED,
                -> if (!closedByUser.get()) moveTo(State.FAILED)
                else -> Unit
            }
        }

        override fun onAddTrack(receiver: RtpReceiver?, streams: Array<out MediaStream>?) {
            // 내려온 오디오 트랙. WebRTC 가 알아서 재생하므로 켜 두기만 하면 된다.
            (receiver?.track() as? AudioTrack)?.let {
                it.setEnabled(true)
                remoteAudio = it
            }
        }

        override fun onSignalingChange(state: PeerConnection.SignalingState?) {}
        override fun onIceConnectionChange(state: PeerConnection.IceConnectionState?) {}
        override fun onIceConnectionReceivingChange(receiving: Boolean) {}
        override fun onIceGatheringChange(state: PeerConnection.IceGatheringState?) {}
        override fun onIceCandidatesRemoved(candidates: Array<out IceCandidate>?) {}
        override fun onAddStream(stream: MediaStream?) {}
        override fun onRemoveStream(stream: MediaStream?) {}
        override fun onDataChannel(channel: org.webrtc.DataChannel?) {}
        override fun onRenegotiationNeeded() {}
    }

    private companion object {
        const val GATHER_GRACE_MS = 500L
        const val GATHER_MAX_MS = 5000L
    }
}
