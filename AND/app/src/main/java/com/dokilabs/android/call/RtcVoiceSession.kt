package com.dokilabs.android.call

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.media.AudioDeviceCallback
import android.media.AudioDeviceInfo
import android.media.AudioManager
import android.media.MediaRecorder
import android.os.Build
import android.util.Log
import androidx.core.content.ContextCompat
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withTimeoutOrNull
import org.webrtc.AudioSource
import org.webrtc.AudioTrack
import org.webrtc.AudioTrackSink
import org.webrtc.DataChannel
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
import java.nio.ByteBuffer
import java.util.UUID
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.coroutines.resume

/**
 * 통화 음성을 WebRTC 로 받는 회선. iOS `RtcVoiceSession.swift` / 웹 `rtcVoiceSession.ts` 이식.
 *
 * **마이크를 실어 보낸다**(iOS 와 같다). 게이트웨이가 올라온 트랙을 받아쓰고, 받아쓴 글자를
 * 데이터 채널 `ctrl` 로 되돌린다. 업로드도 새 연결도 없다 — 이미 서 있는 통화 회선 하나로
 * 오간다. 다만 받아쓰기는 **말할 구간에만** 돈다([setDictating]). 늘 받아쓰면 옆사람 말이나
 * TV 소리가 한 턴을 먹고, 요금도 통화 시간만큼 나간다.
 *
 * RECORD_AUDIO 권한이 없으면 예전처럼 받기 전용(`RECV_ONLY`)으로 연다. 게이트웨이는 offer 의
 * 방향을 보고 답하므로 그 경우에도 목소리는 그대로 내려오고, 대화는 글로 이어진다.
 *
 * 세션은 **앱이 연다.** WebRTC 는 부르는 쪽이 offer 를 내야 하는데 게이트웨이는 그걸 만들 수
 * 없다. 대신 무엇을 말할지는 서버가 정하고, 앱은 회선만 열어 두고 기다린다.
 *
 * `clientId` 는 **세션보다 오래 산다.** 망이 끊겨 세션이 갈려도 서버는 이 값으로 같은
 * 사용자를 찾는다. 대화 턴에 `tts_client_id` 로 실어 보내면 서버 사슬(api → chat-svc →
 * voice-svc)이 이 회선으로 목소리를 흘려보낸다.
 */
class RtcVoiceSession(private val context: Context, private val scope: CoroutineScope) : CallVoice {

    enum class State { IDLE, CONNECTING, CONNECTED, FAILED, CLOSED }

    /** 이 회선의 이름. 대화 턴의 `tts_client_id` 가 된다. */
    override val clientId: String = "and-${UUID.randomUUID()}"

    @Volatile
    var state: State = State.IDLE
        private set

    private val gateway = GatewayClient()
    private var factory: PeerConnectionFactory? = null
    private var pc: PeerConnection? = null
    private var sessionId: String? = null
    private var remoteAudio: AudioTrack? = null
    private val closedByUser = AtomicBoolean(false)

    /**
     * 올려 보내는 마이크. **통화 내내 켜 둔다.** 받아쓰기 구간은 트랙이 아니라 ctrl 의
     * asr_start/asr_stop 으로 여닫는다 — 게이트웨이는 듣지 않는 동안 올라온 프레임을 버린다.
     */
    private var micTrack: AudioTrack? = null
    private var asrLanguage: String? = null
    private var micSource: AudioSource? = null

    /** 받아쓴 글자가 돌아오는 통로. 게이트웨이가 라벨 "ctrl" 만 받는다. */
    private var ctrlChannel: DataChannel? = null

    /** 받아쓴 문장이 갱신될 때마다 메인 스레드에서 불린다. (문장, 확정 여부) */
    override var onTranscript: ((String, Boolean, Boolean) -> Unit)? = null

    /** 게이트웨이가 받아쓰기에 실패했다고 알렸다. 화면에 보여도 되는 문장이 온다. */
    override var onTranscriptError: ((String) -> Unit)? = null

    /**
     * 이 회선이 마이크를 실어 보내는가. 권한이 없던 채로 연 회선은 false 다 — 통화 도중에
     * 권한을 켜도 트랙을 새로 붙이려면 재협상이 필요해서, 다음 통화부터 음성이 된다.
     */
    @Volatile
    override var hasMicrophone: Boolean = false
        private set

    private var onState: ((State) -> Unit)? = null

    /** 캐릭터 목소리가 실제로 나오는가. 원격 트랙 싱크가 잰다(iOS·웹 `SpeechActivity`). */
    override val speech = SpeechActivity()

    /** 끼어들며 받는 소리를 껐다. 켜 있는 동안 싱크가 잰 크기는 버린다. */
    @Volatile private var remoteMuted = false

    /** 내려오는 소리의 크기를 재는 싱크. WebRTC 오디오 스레드에서 10ms 마다 불린다. */
    private val playbackSink = AudioTrackSink { data, bitsPerSample, _, channels, frames, _ ->
        if (remoteMuted || bitsPerSample != 16) return@AudioTrackSink
        speech.noteLevel(pcm16RmsNormalized(data, channels, frames))
    }

    /** 통화 모드로 바꿨는가. 바꾼 것만 되돌린다. */
    private var audioModeTaken = false
    private var scoStarted = false
    private var deviceCallback: AudioDeviceCallback? = null

    fun observe(listener: (State) -> Unit) {
        onState = listener
        listener(state)
    }

    override val isConnected: Boolean get() = state == State.CONNECTED

    override val isClosed: Boolean get() = closedByUser.get()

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
    override suspend fun connect(): Boolean {
        if (closedByUser.get()) return false
        moveTo(State.CONNECTING)

        val config = runCatching { gateway.fetchConfig() }.getOrNull()
        if (config == null) {
            moveTo(State.FAILED)
            return false
        }

        // 통화 모드는 **팩토리·회선을 만들기 전에** 건다. 녹음기(AudioRecord)가 열릴 때의 모드로
        // 에코 제거 경로가 정해지는 기기가 많아서, 다 열린 뒤에 바꾸면 에코 제거가 안 걸린다.
        val withMicrophone = micGranted()
        enterCallAudioMode(communication = withMicrophone)
        ensureFactory()
        val iceServers = config.iceServers.flatMap { server ->
            fun build(urls: List<String>, hostname: String?) = PeerConnection.IceServer.builder(urls)
                .apply { hostname?.let { setHostname(it) } }
                .setUsername(server.username.orEmpty())
                .setPassword(server.credential.orEmpty())
                .createIceServer()
            // 안드로이드 WebRTC 는 TURN 이름을 스스로 풀지 못하고("TURN host lookup received
            // error") TLS TURN(turns:) 소켓도 만들지 못한다. 그대로 넘기면 릴레이 후보가 0개인
            // offer 가 나가 회선이 영영 안 열리고 캐릭터 소리가 나지 않았다(force_relay).
            // 그래서 앱이 이름을 IP 로 풀어 넘기고, 같은 coturn 의 평문 포트도 함께 준다.
            // hostname 을 단 항목에는 IP 주소만 담을 수 있어(WebRTC 규칙) 원래 주소는 따로 둔다.
            val relay = relayTurnUrls(server.urls)
            listOfNotNull(
                relay?.let { build(it.urls, it.hostname) },
                build(server.urls, null),
            )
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

        /*
         * **마이크를 실어 보낸다.** 예전에는 받기만 했다(`RECV_ONLY`) — 사용자 발화가 텍스트뿐이라
         * 보낼 것이 없었다. 이제 게이트웨이가 이 트랙을 받아쓰기로 흘리므로 양방향으로 연다.
         *
         * 트랙은 **켠 채로 둔다.** 예전에는 꺼 두고 판정기가 문을 열 때만 켰는데, WebRTC 는 송신
         * 트랙이 전부 꺼져 있으면 녹음 자체를 멈춘다(AudioState::ShouldRecord). 그러면 판정기가
         * 듣는 크기(SamplesReadyCallback)도 끊겨 문이 영영 안 열렸다 — 마이크가 통째로 죽은 원인이다.
         * 듣지 않는 동안 올라간 소리는 게이트웨이가 버린다(asr_listening=false).
         *
         * 권한이 없으면 예전처럼 받기만 한다. 녹음 장치를 못 여는 트랙을 달면 WebRTC 가 녹음
         * 시작에 실패하며 오류만 쌓는다.
         */
        val source = if (withMicrophone) factory?.createAudioSource(micConstraints()) else null
        if (source != null) {
            val track = factory!!.createAudioTrack("mic0", source)
            track.setEnabled(true)
            micSource = source
            micTrack = track
            connection.addTransceiver(
                track,
                RtpTransceiver.RtpTransceiverInit(RtpTransceiver.RtpTransceiverDirection.SEND_RECV),
            )
            hasMicrophone = true
        } else {
            connection.addTransceiver(
                org.webrtc.MediaStreamTrack.MediaType.MEDIA_TYPE_AUDIO,
                RtpTransceiver.RtpTransceiverInit(RtpTransceiver.RtpTransceiverDirection.RECV_ONLY),
            )
            hasMicrophone = false
        }

        // 받아쓴 글자가 이 통로로 돌아온다. offer 전에 만들어야 SDP 에 실린다.
        ctrlChannel = connection.createDataChannel("ctrl", DataChannel.Init().apply { ordered = true })
            ?.also { it.registerObserver(ctrlObserver(it)) }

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

        routeCallAudio()
        watchAudioDevices()
        return true
    }

    private val audioManager: AudioManager
        get() = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager

    /**
     * 마이크를 쓸 때는 **통화 모드(MODE_IN_COMMUNICATION)** 로 둔다. iOS 가 `.voiceChat` 으로
     * 에코 제거를 켜는 것과 같은 자리다 — 많은 기기가 이 모드에서만 하드웨어 에코 제거를
     * 건다. 없으면 스피커로 나간 캐릭터 목소리를 마이크가 도로 주워, 캐릭터가 방금 한 말을
     * 자기가 받아 적는다. 마이크가 없으면 예전처럼 일반 모드로 둔다.
     */
    private fun enterCallAudioMode(communication: Boolean) {
        if (!communication) return
        runCatching {
            audioManager.mode = AudioManager.MODE_IN_COMMUNICATION
            audioModeTaken = true
        }
    }

    /**
     * 소리를 낼 곳을 고른다([preferredCallDeviceType]). 헤드셋이 있으면 그쪽, 없으면 스피커다.
     * 통화 모드에서 아무것도 안 고르면 이어피스로 나가 안 들린다는 신고가 된다.
     */
    private fun routeCallAudio() {
        runCatching {
            val audio = audioManager
            if (audioModeTaken && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val devices = audio.availableCommunicationDevices
                val type = preferredCallDeviceType(devices.map { it.type })
                devices.firstOrNull { it.type == type }?.let { audio.setCommunicationDevice(it) }
                return@runCatching
            }
            val outputs = audio.getDevices(AudioManager.GET_DEVICES_OUTPUTS).map { it.type }
            @Suppress("DEPRECATION")
            when (preferredCallDeviceType(outputs)) {
                AudioDeviceInfo.TYPE_WIRED_HEADSET, AudioDeviceInfo.TYPE_WIRED_HEADPHONES,
                AudioDeviceInfo.TYPE_USB_HEADSET -> {
                    stopSco(audio)
                    audio.isSpeakerphoneOn = false
                }
                // 블루투스 SCO 는 통화 모드에서만 의미가 있다(받기 전용 회선은 미디어 경로로 나간다).
                AudioDeviceInfo.TYPE_BLUETOOTH_SCO -> if (audioModeTaken) {
                    audio.isSpeakerphoneOn = false
                    if (!scoStarted) { audio.startBluetoothSco(); scoStarted = true }
                    audio.isBluetoothScoOn = true
                } else audio.isSpeakerphoneOn = false
                else -> {
                    stopSco(audio)
                    audio.isSpeakerphoneOn = true
                }
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun stopSco(audio: AudioManager) {
        if (!scoStarted) return
        audio.isBluetoothScoOn = false
        audio.stopBluetoothSco()
        scoStarted = false
    }

    /** 통화 도중 이어폰을 꽂거나 빼면 다시 고른다. */
    private fun watchAudioDevices() {
        if (deviceCallback != null) return
        val callback = object : AudioDeviceCallback() {
            override fun onAudioDevicesAdded(addedDevices: Array<out AudioDeviceInfo>?) {
                if (!closedByUser.get()) routeCallAudio()
            }
            override fun onAudioDevicesRemoved(removedDevices: Array<out AudioDeviceInfo>?) {
                if (!closedByUser.get()) routeCallAudio()
            }
        }
        deviceCallback = callback
        runCatching { audioManager.registerAudioDeviceCallback(callback, android.os.Handler(android.os.Looper.getMainLooper())) }
    }

    /** 통화를 나가면 오디오 모드를 되돌린다. 통화 모드가 남으면 다른 앱 소리까지 통화 음량을 탄다. */
    private fun restoreAudioMode() {
        runCatching {
            val audio = audioManager
            deviceCallback?.let { audio.unregisterAudioDeviceCallback(it) }
            deviceCallback = null
            stopSco(audio)
            if (!audioModeTaken) return@runCatching
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) audio.clearCommunicationDevice()
            audio.mode = AudioManager.MODE_NORMAL
            audioModeTaken = false
        }
    }

    /**
     * 말할 구간을 연다/닫는다(iOS `setDictating`).
     *
     * 회선은 통화 내내 열려 있지만 **받아쓰기는 이 구간에만** 돈다. 한 통화가 열 턴뿐이라
     * 잡음이 먹는 한 번이 판을 끝낸다.
     */
    override fun setAsrLanguage(language: String?) {
        asrLanguage = language
    }

    /**
     * 받아쓰기 구간을 여닫는다. **트랙은 건드리지 않는다** — 끄면 WebRTC 가 녹음을 멈춰
     * 판정기가 듣는 크기까지 끊긴다(위 connect 주석). 게이트웨이가 asr_start~asr_stop 사이의
     * 프레임만 받아쓰고 나머지는 버린다.
     */
    override fun setDictating(on: Boolean) {
        sendCtrl(asrCtrlPayload(on, asrLanguage))
    }

    /**
     * 받는 소리를 끈다/켠다(iOS·웹 `setMuted`). 끼어들 때 끄고, 새 턴이 접수되면 켠다.
     * 게이트웨이 flush 가 대기열을 버려도 이미 내려온 꼬리는 남는다 — 그걸 여기서 막는다.
     * 끄는 순간 '말하는 중'도 바로 내린다.
     */
    override fun setRemoteMuted(muted: Boolean) {
        remoteMuted = muted
        runCatching { remoteAudio?.setEnabled(!muted) }
        if (muted) speech.silence()
    }

    private fun sendCtrl(payload: String) {
        // 조용히 실패하지 않는다. 채널이 아직 안 열렸으면 그 사실이 보여야
        // "마이크는 켜지는데 아무 일도 안 난다"의 원인을 찾을 수 있다.
        val channel = ctrlChannel
        if (channel == null) {
            Log.w(TAG, "ctrl 없음 — $payload")
            return
        }
        if (channel.state() != DataChannel.State.OPEN) {
            Log.w(TAG, "ctrl 안 열림(${channel.state()}) — $payload")
            return
        }
        val bytes = payload.toByteArray(Charsets.UTF_8)
        runCatching { channel.send(DataChannel.Buffer(ByteBuffer.wrap(bytes), false)) }
    }

    private fun ctrlObserver(channel: DataChannel) = object : DataChannel.Observer {
        override fun onBufferedAmountChange(previousAmount: Long) {}
        override fun onStateChange() {}

        /** 게이트웨이가 받아쓴 글자를 보낸다. 형식은 [parseAsrEvent]. */
        override fun onMessage(buffer: DataChannel.Buffer) {
            if (buffer.binary) return
            val data = buffer.data
            val bytes = ByteArray(data.remaining()).also { data.get(it) }
            val event = parseAsrEvent(String(bytes, Charsets.UTF_8)) ?: return
            scope.launch(Dispatchers.Main) {
                if (ctrlChannel !== channel) return@launch
                when (event) {
                    is AsrEvent.Transcript -> onTranscript?.invoke(event.text, event.isFinal, event.review)
                    is AsrEvent.Failed -> onTranscriptError?.invoke(event.message)
                }
            }
        }
    }

    private fun micGranted(): Boolean =
        ContextCompat.checkSelfPermission(context, Manifest.permission.RECORD_AUDIO) ==
            PackageManager.PERMISSION_GRANTED

    /** 소프트웨어 에코 제거·잡음 억제를 켠다. 하드웨어 쪽이 없는 기기에서도 한 겹은 걸린다. */
    private fun micConstraints() = MediaConstraints().apply {
        mandatory.add(MediaConstraints.KeyValuePair("googEchoCancellation", "true"))
        mandatory.add(MediaConstraints.KeyValuePair("googNoiseSuppression", "true"))
        mandatory.add(MediaConstraints.KeyValuePair("googAutoGainControl", "true"))
        mandatory.add(MediaConstraints.KeyValuePair("googHighpassFilter", "true"))
    }

    /** 캐릭터가 하던 말을 끊는다(사용자가 끼어들 때). */
    override fun flush() {
        val id = sessionId ?: return
        scope.launch { gateway.flush(id) }
    }

    override fun close() {
        if (!closedByUser.compareAndSet(false, true)) return
        val id = sessionId
        sessionId = null
        runCatching { remoteAudio?.removeSink(playbackSink) }
        remoteAudio = null
        speech.silence()
        runCatching { micTrack?.setEnabled(false) }
        runCatching { ctrlChannel?.unregisterObserver() }
        runCatching { ctrlChannel?.close() }
        ctrlChannel = null
        onTranscript = null
        onTranscriptError = null
        // 회선을 닫으면 송신 스트림이 사라지고 WebRTC 가 녹음을 멈춘다.
        runCatching { pc?.close() }
        pc = null
        micTrack = null
        micSource = null
        restoreAudioMode()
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
        /*
         * 하드웨어 에코 제거·잡음 억제를 켠다. 꺼 두면 스피커로 나간 캐릭터 목소리를 마이크가
         * 도로 주워 받아 적는다(iOS `.voiceChat` 과 같은 이유). 기기가 지원하지 않으면 WebRTC 가
         * 알아서 건너뛰고 소프트웨어 쪽(micConstraints)만 남는다.
         *
         * 녹음 원본의 크기는 여기서 잰다. 이 콜백은 **녹음이 돌 때만** 불린다 — 송신 트랙이
         * 전부 꺼지면 WebRTC 가 녹음을 멈추므로, 마이크 트랙은 통화 내내 켜 둔다(connect 주석).
         *
         * 녹음 원본은 통화용(VOICE_COMMUNICATION), 모노로 못박는다. 기본값에 맡기면 기기에 따라
         * 에코 제거가 빠진 경로가 잡힌다.
         */
        val audioModule = JavaAudioDeviceModule.builder(context)
            .setAudioSource(MediaRecorder.AudioSource.VOICE_COMMUNICATION)
            .setUseStereoInput(false)
            .setUseStereoOutput(false)
            .setUseHardwareAcousticEchoCanceler(true)
            .setUseHardwareNoiseSuppressor(true)
            .setSamplesReadyCallback { samples ->
                MicLevel.note(pcm16Rms(samples.data, samples.channelCount))
            }
            .setAudioRecordErrorCallback(object : JavaAudioDeviceModule.AudioRecordErrorCallback {
                override fun onWebRtcAudioRecordInitError(errorMessage: String?) {
                    Log.w(TAG, "녹음 초기화 실패: $errorMessage")
                }
                override fun onWebRtcAudioRecordStartError(
                    errorCode: JavaAudioDeviceModule.AudioRecordStartErrorCode?,
                    errorMessage: String?,
                ) {
                    Log.w(TAG, "녹음 시작 실패: $errorCode $errorMessage")
                }
                override fun onWebRtcAudioRecordError(errorMessage: String?) {
                    Log.w(TAG, "녹음 오류: $errorMessage")
                }
            })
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
            // 재생 크기는 싱크로 잰다 — '말하는 중' 판단과 판정기 문턱이 이걸 본다.
            (receiver?.track() as? AudioTrack)?.let {
                it.setEnabled(!remoteMuted)
                it.addSink(playbackSink)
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

    private class RelayTurn(val urls: List<String>, val hostname: String)

    /**
     * `turns:turn1.dev.dokilabs.com:5349?transport=tcp` 를
     * `turn:<IP>:3478?transport=udp`·`turn:<IP>:3478?transport=tcp`·`turns:<IP>:5349?transport=tcp`
     * (+ hostname) 로 바꾼다. 평문 3478 은 coturn 기본 포트이고 dev·운영 보안 그룹이 연다.
     * 이름을 못 풀면 null — 원래 주소만 쓴다.
     */
    private suspend fun relayTurnUrls(urls: List<String>): RelayTurn? =
        kotlinx.coroutines.withContext(Dispatchers.IO) {
            var hostname: String? = null
            val out = LinkedHashSet<String>()
            for (url in urls) {
                val (scheme, host, rest) = TURN_URL.matchEntire(url)?.destructured ?: continue
                if (host.startsWith("[") || host.all { it.isDigit() || it == '.' }) continue
                val address = runCatching {
                    java.net.InetAddress.getAllByName(host).let { all ->
                        all.firstOrNull { it is java.net.Inet4Address } ?: all.firstOrNull()
                    }
                }.getOrNull() ?: continue
                val ip = address.hostAddress?.let { if (address is java.net.Inet6Address) "[$it]" else it } ?: continue
                hostname = hostname ?: host
                out += "turn:$ip:$PLAIN_TURN_PORT?transport=udp"
                out += "turn:$ip:$PLAIN_TURN_PORT?transport=tcp"
                out += "$scheme:$ip$rest"
            }
            hostname?.let { RelayTurn(out.toList(), it) }
        }

    private companion object {
        val TURN_URL = Regex("^(turns?):([^:?]+)(.*)$")
        const val PLAIN_TURN_PORT = 3478
        const val TAG = "doki.rtc"
        const val GATHER_GRACE_MS = 500L
        const val GATHER_MAX_MS = 5000L
    }
}
