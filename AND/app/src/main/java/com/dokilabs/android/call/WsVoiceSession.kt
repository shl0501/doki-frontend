package com.dokilabs.android.call

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.AudioDeviceCallback
import android.media.AudioDeviceInfo
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioRecord
import android.media.AudioTrack
import android.media.MediaRecorder
import android.media.audiofx.AcousticEchoCanceler
import android.media.audiofx.AudioEffect
import android.media.audiofx.AutomaticGainControl
import android.media.audiofx.NoiseSuppressor
import android.os.Build
import android.util.Log
import androidx.core.content.ContextCompat
import com.dokilabs.android.BuildConfig
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withTimeoutOrNull
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.Response
import okhttp3.WebSocket
import okhttp3.WebSocketListener
import okio.ByteString
import okio.ByteString.Companion.toByteString
import org.json.JSONObject
import java.nio.ByteBuffer
import java.util.UUID
import java.util.concurrent.LinkedBlockingDeque
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger

/**
 * 통화 음성을 **WebSocket 하나로** 주고받는 회선(게이트웨이 `/api/ws`).
 *
 * WebRTC 회선([RtcVoiceSession])은 TURN 을 거쳐야만 열렸는데, 안드로이드 WebRTC 빌드가 TURN 이름을
 * 풀지 못하고 TLS TURN 소켓도 만들지 못해 실기기에서 소리가 나지 않았다(2026-10-20). WebSocket 은
 * 앱이 이미 쓰는 HTTPS 와 같은 길(443)이라 API 가 닿는 곳이면 음성도 닿는다.
 *
 * 선로 형식(게이트웨이 `session/ws_transport.py`):
 * - 열면 `open{client_id}` 를 보내고 `hello{session_id, resume_token}` 을 받는다
 * - 내려오는 바이너리 = 캐릭터 음성, 24kHz 모노 s16le 20ms. 서버가 실시간으로 맞춰 보낸다
 * - 올려 보내는 바이너리 = 마이크, 같은 형식. **받아쓰기 구간에만** 보낸다(데이터를 아낀다)
 * - 텍스트 = asr_start/asr_stop/flush/close/ping 과 asr/asr_error/flushed 등 이벤트
 *
 * WebRTC 가 해 주던 것을 여기서 직접 한다:
 * - 재생: [AudioTrack](통화용). 짧은 재생 버퍼([PREBUFFER_FRAMES])로 망 흔들림을 흡수한다
 * - 녹음: [AudioRecord](VOICE_COMMUNICATION) + 기기 에코 제거·잡음 억제·자동 볼륨
 * - 끊김: 자동 재연결 + 이어받기(resume). 서버는 끊긴 세션을 60초 동안 살려 둔다
 */
class WsVoiceSession(private val context: Context, private val scope: CoroutineScope) : CallVoice {

    override val clientId: String = "and-${UUID.randomUUID()}"

    private val wsUrl = BuildConfig.GATEWAY_BASE_URL.trimEnd('/') + "/api/ws"
    private val client = OkHttpClient.Builder()
        .connectTimeout(8, TimeUnit.SECONDS)
        .readTimeout(0, TimeUnit.MILLISECONDS)
        // ALB 는 60초, CloudFront 는 30초 동안 아무것도 안 오가면 끊는다. 침묵이 길어도 붙어 있게.
        .pingInterval(20, TimeUnit.SECONDS)
        .build()

    @Volatile private var socket: WebSocket? = null
    /** 지금 붙어 있는 소켓의 번호. 낡은 소켓의 늦은 콜백이 새 연결을 헐지 않게 한다. */
    private val generation = AtomicInteger(0)
    @Volatile private var connected = false
    @Volatile private var sessionId: String? = null
    @Volatile private var resumeToken: String? = null
    private val closedByUser = AtomicBoolean(false)
    private var reconnectJob: Job? = null

    override val isConnected: Boolean get() = connected

    override val isClosed: Boolean get() = closedByUser.get()

    @Volatile
    override var hasMicrophone: Boolean = false
        private set

    override val speech = SpeechActivity()
    override var onTranscript: ((String, Boolean, Boolean) -> Unit)? = null
    override var onTranscriptError: ((String) -> Unit)? = null

    @Volatile private var asrLanguage: String? = null
    @Volatile private var dictating = false
    @Volatile private var remoteMuted = false

    // ── 재생 ─────────────────────────────────────────────────────────────
    private val playQueue = LinkedBlockingDeque<ByteArray>(MAX_QUEUED_FRAMES)
    private val playerLock = Any()
    private var player: AudioTrack? = null
    private var playThread: Thread? = null
    private val running = AtomicBoolean(false)

    // ── 녹음 ─────────────────────────────────────────────────────────────
    private var recorder: AudioRecord? = null
    private var recordRate = WIRE_RATE
    private var micThread: Thread? = null
    private val effects = mutableListOf<AudioEffect>()

    // ── 오디오 모드·장치 ────────────────────────────────────────────────
    private var audioModeTaken = false
    private var scoStarted = false
    private var deviceCallback: AudioDeviceCallback? = null
    private val audioManager: AudioManager
        get() = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager

    /**
     * 회선을 연다. 소리가 오갈 수 있게 되면 true.
     *
     * 실패해도 뒤에서 다시 붙어 본다 — 붙는 순간부터 [isConnected] 가 참이 되고, 화면은 다음
     * 턴부터 `tts_client_id` 를 실어 보낸다.
     */
    override suspend fun connect(): Boolean {
        if (closedByUser.get()) return false
        val withMicrophone = micGranted()
        // 통화 모드는 녹음기를 열기 **전에** 건다. 열릴 때의 모드로 에코 제거 경로가 정해지는 기기가 많다.
        enterCallAudioMode(withMicrophone)
        startPlayer()
        if (withMicrophone) hasMicrophone = startRecorder()
        routeCallAudio()
        watchAudioDevices()
        val ok = openSocket()
        if (!ok) scheduleReconnect()
        return ok
    }

    override fun setAsrLanguage(language: String?) {
        asrLanguage = language
    }

    override fun setDictating(on: Boolean) {
        dictating = on
        send(asrCtrlPayload(on, asrLanguage))
    }

    override fun setRemoteMuted(muted: Boolean) {
        remoteMuted = muted
        if (muted) {
            dropPlayback()
            speech.silence()
        }
    }

    override fun flush() {
        // 연결 안에서 끊는다. 박스가 둘이어도 이 세션을 가진 박스로 간다.
        send("""{"event":"flush"}""")
        dropPlayback()
    }

    override fun close() {
        if (!closedByUser.compareAndSet(false, true)) return
        reconnectJob?.cancel()
        reconnectJob = null
        connected = false
        generation.incrementAndGet()
        socket?.let { ws ->
            // 끊긴 것과 달리 서버가 이어받기를 기다리지 않게 알린다.
            ws.send("""{"event":"close"}""")
            ws.close(1000, "bye")
        }
        socket = null
        onTranscript = null
        onTranscriptError = null
        running.set(false)
        stopRecorder()
        stopPlayer()
        speech.silence()
        restoreAudioMode()
    }

    /* ------------------------------- 소켓 ------------------------------- */

    private fun send(text: String) {
        val ws = socket
        if (ws == null || !connected) {
            Log.w(TAG, "소켓 없음 — $text")
            return
        }
        ws.send(text)
    }

    /** 소켓 하나를 열고 hello 를 받을 때까지 기다린다. 이어받을 세션이 있으면 resume 으로 연다. */
    private suspend fun openSocket(): Boolean {
        val gen = generation.incrementAndGet()
        val ready = CompletableDeferred<Boolean>()
        val request = Request.Builder().url(wsUrl).build()
        val listener = object : WebSocketListener() {
            override fun onOpen(webSocket: WebSocket, response: Response) {
                if (gen != generation.get()) return
                val open = JSONObject().put("event", "open").put("client_id", clientId)
                val sid = sessionId
                val token = resumeToken
                if (sid != null && token != null) {
                    open.put("resume", JSONObject().put("session_id", sid).put("token", token))
                }
                webSocket.send(open.toString())
            }

            override fun onMessage(webSocket: WebSocket, bytes: ByteString) {
                if (gen != generation.get() || remoteMuted) return
                // 앱이 못 따라가면 오래된 것부터 버린다 — 늦은 소리는 소리가 아니다.
                val frame = bytes.toByteArray()
                if (!playQueue.offerLast(frame)) {
                    playQueue.pollFirst()
                    playQueue.offerLast(frame)
                }
            }

            override fun onMessage(webSocket: WebSocket, text: String) {
                if (gen != generation.get()) return
                val payload = runCatching { JSONObject(text) }.getOrNull() ?: return
                when (payload.optString("event")) {
                    "hello" -> {
                        sessionId = payload.optString("session_id").takeIf { it.isNotBlank() }
                        resumeToken = payload.optString("resume_token").takeIf { it.isNotBlank() }
                        socket = webSocket
                        connected = true
                        ready.complete(true)
                        // 이어받기 직후 받아쓰기 구간이 열려 있었으면 다시 연다.
                        if (dictating) webSocket.send(asrCtrlPayload(true, asrLanguage))
                    }
                    "error" -> {
                        // 4409: 이어받을 세션이 없다(유예가 지났다). 다음에는 새로 연다.
                        if (payload.optInt("code") == 4409) {
                            sessionId = null
                            resumeToken = null
                        }
                        Log.w(TAG, "게이트웨이 거절 ${payload.optInt("code")} ${payload.optString("message")}")
                    }
                    "flushed" -> dropPlayback()
                    else -> {
                        val event = parseAsrEvent(text) ?: return
                        scope.launch(Dispatchers.Main) {
                            if (gen != generation.get()) return@launch
                            when (event) {
                                is AsrEvent.Transcript -> onTranscript?.invoke(event.text, event.isFinal, event.review)
                                is AsrEvent.Failed -> onTranscriptError?.invoke(event.message)
                            }
                        }
                    }
                }
            }

            override fun onClosed(webSocket: WebSocket, code: Int, reason: String) = lost(code, reason)

            override fun onFailure(webSocket: WebSocket, t: Throwable, response: Response?) =
                lost(-1, t.message.orEmpty())

            private fun lost(code: Int, reason: String) {
                ready.complete(false)
                if (gen != generation.get()) return
                connected = false
                socket = null
                Log.w(TAG, "소켓 끊김 $code $reason")
                if (!closedByUser.get()) scheduleReconnect()
            }
        }
        val ws = client.newWebSocket(request, listener)
        val ok = withTimeoutOrNull(OPEN_TIMEOUT_MS) { ready.await() } ?: false
        if (!ok && gen == generation.get()) ws.cancel()
        return ok
    }

    /** 끊기면 1·2·4·8초 간격으로 다시 붙는다. 서버가 세션을 60초 살려 두므로 그 안이면 이어받는다. */
    private fun scheduleReconnect() {
        if (closedByUser.get() || reconnectJob?.isActive == true) return
        reconnectJob = scope.launch {
            var wait = 1_000L
            while (isActive && !closedByUser.get() && !connected) {
                delay(wait)
                if (closedByUser.get()) break
                if (openSocket()) break
                wait = (wait * 2).coerceAtMost(8_000L)
            }
        }
    }

    /* ------------------------------- 재생 ------------------------------- */

    private fun startPlayer() {
        if (player != null) return
        val minBuf = AudioTrack.getMinBufferSize(WIRE_RATE, AudioFormat.CHANNEL_OUT_MONO, AudioFormat.ENCODING_PCM_16BIT)
        val track = runCatching {
            AudioTrack.Builder()
                .setAudioAttributes(
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_VOICE_COMMUNICATION)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                        .build(),
                )
                .setAudioFormat(
                    AudioFormat.Builder()
                        .setSampleRate(WIRE_RATE)
                        .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
                        .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
                        .build(),
                )
                .setBufferSizeInBytes(maxOf(minBuf, FRAME_BYTES * 6))
                .setTransferMode(AudioTrack.MODE_STREAM)
                .build()
        }.getOrElse {
            Log.w(TAG, "재생기 생성 실패: ${it.message}")
            return
        }
        player = track
        track.play()
        running.set(true)
        playThread = Thread({ playLoop(track) }, "doki-ws-play").apply { start() }
    }

    /**
     * 받은 음성을 쓴다. 비었다가 다시 오면 [PREBUFFER_FRAMES] 만큼 모았다가 시작한다 —
     * 한 덩어리씩 바로 쓰면 망이 조금만 흔들려도 뚝뚝 끊긴다.
     */
    private fun playLoop(track: AudioTrack) {
        var starved = true
        while (running.get()) {
            val frame = playQueue.pollFirst(100, TimeUnit.MILLISECONDS)
            if (frame == null) {
                starved = true
                continue
            }
            if (starved) {
                val deadline = System.nanoTime() + PREBUFFER_WAIT_MS * 1_000_000
                while (running.get() && playQueue.size < PREBUFFER_FRAMES - 1 && System.nanoTime() < deadline) {
                    Thread.sleep(5)
                }
                starved = false
            }
            if (remoteMuted) continue
            synchronized(playerLock) {
                if (player !== track) return
                track.write(frame, 0, frame.size)
            }
            speech.noteLevel(pcm16RmsNormalized(ByteBuffer.wrap(frame), 1, frame.size / 2))
        }
    }

    /** 끼어들기·음소거: 쌓인 것과 재생기 안에 이미 들어간 꼬리까지 버린다. */
    private fun dropPlayback() {
        playQueue.clear()
        synchronized(playerLock) {
            val track = player ?: return
            runCatching {
                track.pause()
                track.flush()
                track.play()
            }
        }
    }

    private fun stopPlayer() {
        playQueue.clear()
        synchronized(playerLock) {
            runCatching { player?.pause() }
            runCatching { player?.flush() }
            runCatching { player?.release() }
            player = null
        }
        playThread = null
    }

    /* ------------------------------- 녹음 ------------------------------- */

    private fun micGranted(): Boolean =
        ContextCompat.checkSelfPermission(context, Manifest.permission.RECORD_AUDIO) ==
            PackageManager.PERMISSION_GRANTED

    /**
     * 통화용(VOICE_COMMUNICATION) 녹음기를 열고 기기의 에코 제거·잡음 억제·자동 볼륨을 켠다.
     * 24kHz 를 못 여는 기기는 48kHz 로 열고 반으로 줄인다.
     *
     * 녹음은 통화 내내 돈다 — 판정기(VoiceGate)가 듣는 크기가 여기서 나온다([MicLevel]).
     * 게이트웨이로는 받아쓰기 구간에만 보낸다.
     */
    @SuppressLint("MissingPermission")
    private fun startRecorder(): Boolean {
        if (!micGranted()) return false
        for (rate in intArrayOf(WIRE_RATE, WIRE_RATE * 2)) {
            val minBuf = AudioRecord.getMinBufferSize(rate, AudioFormat.CHANNEL_IN_MONO, AudioFormat.ENCODING_PCM_16BIT)
            if (minBuf <= 0) continue
            val frameBytes = rate / 50 * 2
            val rec = runCatching {
                AudioRecord(
                    MediaRecorder.AudioSource.VOICE_COMMUNICATION,
                    rate,
                    AudioFormat.CHANNEL_IN_MONO,
                    AudioFormat.ENCODING_PCM_16BIT,
                    maxOf(minBuf, frameBytes * 4),
                )
            }.getOrNull() ?: continue
            if (rec.state != AudioRecord.STATE_INITIALIZED) {
                rec.release()
                continue
            }
            attachEffects(rec.audioSessionId)
            runCatching { rec.startRecording() }.onFailure {
                Log.w(TAG, "녹음 시작 실패: ${it.message}")
                releaseEffects()
                rec.release()
                return false
            }
            recorder = rec
            recordRate = rate
            running.set(true)
            micThread = Thread({ micLoop(rec, frameBytes, rate) }, "doki-ws-mic").apply { start() }
            return true
        }
        Log.w(TAG, "녹음기를 열지 못했습니다")
        return false
    }

    private fun attachEffects(audioSession: Int) {
        // 기기가 지원하는 것만 켠다. 없는 기기에서도 판정기가 캐릭터가 말하는 동안은 받아쓰기를 열지 않는다.
        if (AcousticEchoCanceler.isAvailable()) {
            runCatching { AcousticEchoCanceler.create(audioSession)?.also { it.enabled = true; effects += it } }
        }
        if (NoiseSuppressor.isAvailable()) {
            runCatching { NoiseSuppressor.create(audioSession)?.also { it.enabled = true; effects += it } }
        }
        if (AutomaticGainControl.isAvailable()) {
            runCatching { AutomaticGainControl.create(audioSession)?.also { it.enabled = true; effects += it } }
        }
        Log.i(TAG, "녹음 효과: ${effects.joinToString { it.javaClass.simpleName }.ifEmpty { "없음" }}")
    }

    private fun releaseEffects() {
        effects.forEach { runCatching { it.release() } }
        effects.clear()
    }

    private fun micLoop(rec: AudioRecord, frameBytes: Int, rate: Int) {
        val buf = ByteArray(frameBytes)
        while (running.get()) {
            var read = 0
            while (read < frameBytes && running.get()) {
                val n = rec.read(buf, read, frameBytes - read)
                if (n <= 0) break
                read += n
            }
            if (read < frameBytes) {
                if (!running.get()) break
                continue
            }
            MicLevel.note(pcm16Rms(buf, 1))
            if (!dictating || !connected) continue
            val ws = socket ?: continue
            val out = if (rate == WIRE_RATE) buf.toByteString() else halve(buf).toByteString()
            ws.send(out)
        }
    }

    private fun stopRecorder() {
        val rec = recorder ?: return
        recorder = null
        runCatching { rec.stop() }
        releaseEffects()
        runCatching { rec.release() }
        micThread = null
    }

    /* --------------------------- 오디오 모드·장치 --------------------------- */
    // RtcVoiceSession 과 같은 규칙이다. WebRTC 회선을 걷어낼 때 이쪽만 남긴다.

    private fun enterCallAudioMode(communication: Boolean) {
        if (!communication) return
        runCatching {
            audioManager.mode = AudioManager.MODE_IN_COMMUNICATION
            audioModeTaken = true
        }
    }

    /** 헤드셋이 있으면 그쪽, 없으면 스피커([preferredCallDeviceType]). 아무것도 안 고르면 이어피스로 나간다. */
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

    private companion object {
        const val TAG = "doki.ws"
        /** 선로 형식. 게이트웨이 `ws_transport.WIRE_FORMAT` 과 같다. */
        const val WIRE_RATE = 24_000
        const val FRAME_BYTES = WIRE_RATE / 50 * 2 // 20ms = 960바이트
        /** 비었다가 다시 올 때 모아 두는 양(80ms). 짧으면 끊기고 길면 늦다. */
        const val PREBUFFER_FRAMES = 4
        const val PREBUFFER_WAIT_MS = 120L
        /** 이만큼(2초) 넘게 쌓이면 오래된 것부터 버린다. */
        const val MAX_QUEUED_FRAMES = 100
        const val OPEN_TIMEOUT_MS = 8_000L
    }
}

/** 48kHz 모노 s16le → 24kHz(이웃 두 샘플 평균). 24kHz 녹음을 못 여는 기기용. */
internal fun halve(pcm48k: ByteArray): ByteArray {
    val out = ByteArray(pcm48k.size / 2)
    var i = 0
    var o = 0
    while (i + 3 < pcm48k.size) {
        val a = ((pcm48k[i + 1].toInt() shl 8) or (pcm48k[i].toInt() and 0xFF)).toShort().toInt()
        val b = ((pcm48k[i + 3].toInt() shl 8) or (pcm48k[i + 2].toInt() and 0xFF)).toShort().toInt()
        val v = (a + b) / 2
        out[o] = (v and 0xFF).toByte()
        out[o + 1] = ((v shr 8) and 0xFF).toByte()
        i += 4
        o += 2
    }
    return out
}
