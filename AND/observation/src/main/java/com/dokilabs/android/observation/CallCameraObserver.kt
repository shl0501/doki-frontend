package com.dokilabs.android.observation

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Matrix
import android.os.SystemClock
import android.util.Log
import android.util.Size
import androidx.camera.core.CameraSelector
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.ImageProxy
import androidx.camera.core.Preview
import androidx.camera.core.resolutionselector.ResolutionSelector
import androidx.camera.core.resolutionselector.ResolutionStrategy
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.core.content.ContextCompat
import androidx.lifecycle.LifecycleOwner
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger

/**
 * 통화 화면의 전면 카메라를 **폰 안에서만** 읽어 표정·손짓·자세 관찰을 모은다(iOS `CallCameraObserver`).
 *
 * 지키는 것
 * - 프레임은 메모리에서 읽고 버린다. 디스크에 쓰지 않고 서버로 보내지 않는다. 턴에 실리는 것은 열쇠와 시간뿐이다.
 * - 통화 음성 회선(WebRTC)에 영상 트랙을 얹지 않는다. 마이크도 건드리지 않는다.
 * - 얼굴이 둘 이상 보이면 분석을 멈추고 '여러 사람'만 알린다.
 * - 끄면(통화 종료·배경 전환·화면 이탈 포함) 카메라를 놓고 모아 둔 관찰도 버린다.
 *
 * 분석은 사람이 보일 때 최대 10Hz, 안 보이면 3Hz. 한 장 처리가 길면 그 1.6배 간격으로 늦춘다(최대 0.5초, iOS 와 같다).
 * 상태 변경([start]·[stop]·[close])은 메인 스레드에서 부른다.
 */
class CallCameraObserver(context: Context) : AutoCloseable {
    enum class State { OFF, STARTING, RUNNING, DENIED, UNAVAILABLE }

    private val appContext = context.applicationContext
    private val stateFlow = MutableStateFlow(State.OFF)
    val state: StateFlow<State> = stateFlow.asStateFlow()
    private val multipleFlow = MutableStateFlow(false)
    /** 얼굴이 둘 이상 보여 분석을 멈춘 상태. */
    val multiplePeople: StateFlow<Boolean> = multipleFlow.asStateFlow()
    val isOn: Boolean get() = stateFlow.value == State.STARTING || stateFlow.value == State.RUNNING

    /** 내 카메라 화면. 앱이 PreviewView 의 surfaceProvider 를 붙인다. 영상은 이 화면 밖으로 나가지 않는다. */
    val preview: Preview = Preview.Builder().build()

    private val executor: ExecutorService = Executors.newSingleThreadExecutor { task -> Thread(task, "call-camera-analysis") }
    private val generation = AtomicInteger(0)
    private val speaking = AtomicBoolean(false)
    private val closed = AtomicBoolean(false)
    private val motion = PhoneMotion(appContext)

    // 메인 스레드 전용
    private var provider: ProcessCameraProvider? = null

    // 분석 스레드 전용
    private var analyzer: FrameAnalyzer? = null
    private var analyzerFailed = false
    private var runGeneration = -1
    private var tracker = ObservationTracker()
    private var startedAt = 0L
    private var nextFrameAt = 0L
    private var smooth: Map<String, Double> = emptyMap()
    private val shapeHistory = ArrayDeque<List<String>>()
    private var multiple = false
    private var lastMultipleAt = 0L
    private var lastEmitAt = 0L
    private var lastEmitKeys: List<String> = emptyList()
    private var statFrames = 0
    private var statMs = 0L
    private var statSince = 0L

    // lock 으로 지킨다
    private val lock = Any()
    private val buffer = ObservationBuffer()
    private var multipleSince: Long? = null

    /** 권한이 있으면 전면 카메라를 켠다. 권한은 화면이 미리 받는다 — 없으면 [State.DENIED]. */
    fun start(owner: LifecycleOwner) {
        if (isOn || closed.get()) return
        if (ContextCompat.checkSelfPermission(appContext, Manifest.permission.CAMERA) != PackageManager.PERMISSION_GRANTED) {
            stateFlow.value = State.DENIED
            return
        }
        val run = generation.incrementAndGet()
        stateFlow.value = State.STARTING
        multipleFlow.value = false
        clearObservations()
        motion.start()
        // 모델(약 17MB)은 처음 켤 때 한 번 읽는다. 카메라가 열리는 동안 미리.
        executor.execute { loadAnalyzer(run) }
        val future = ProcessCameraProvider.getInstance(appContext)
        future.addListener({
            if (generation.get() != run || closed.get()) return@addListener
            try {
                val cameraProvider = future.get()
                provider = cameraProvider
                if (!cameraProvider.hasCamera(CameraSelector.DEFAULT_FRONT_CAMERA)) {
                    markUnavailable(run, null)
                    return@addListener
                }
                val analysis = ImageAnalysis.Builder()
                    .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST)
                    .setOutputImageFormat(ImageAnalysis.OUTPUT_IMAGE_FORMAT_RGBA_8888)
                    .setResolutionSelector(
                        ResolutionSelector.Builder()
                            .setResolutionStrategy(
                                ResolutionStrategy(Size(640, 480), ResolutionStrategy.FALLBACK_RULE_CLOSEST_LOWER_THEN_HIGHER),
                            )
                            .build(),
                    )
                    .build()
                analysis.setAnalyzer(executor) { image -> analyze(image, run) }
                cameraProvider.unbindAll()
                cameraProvider.bindToLifecycle(owner, CameraSelector.DEFAULT_FRONT_CAMERA, preview, analysis)
                if (generation.get() == run) stateFlow.value = State.RUNNING
            } catch (error: Exception) {
                markUnavailable(run, error)
            }
        }, ContextCompat.getMainExecutor(appContext))
    }

    /** 끈다. 모아 둔 관찰도 버린다 — 끈 뒤의 턴에 실리면 안 된다. */
    fun stop() {
        generation.incrementAndGet()
        val wasOn = isOn
        if (wasOn) stateFlow.value = State.OFF
        multipleFlow.value = false
        clearObservations()
        motion.stop()
        if (wasOn) provider?.unbindAll()
    }

    /** 권한 거부·사용 불가 안내를 닫았을 때. */
    fun acknowledgeProblem() {
        if (stateFlow.value == State.DENIED || stateFlow.value == State.UNAVAILABLE) stateFlow.value = State.OFF
    }

    /** 사용자가 말하는 중인가. 말하는 동안에는 입이 계속 움직여 입 모양 항목을 내지 않는다. */
    fun setSpeaking(value: Boolean) = speaking.set(value)

    /**
     * 이번 사용자 턴에 실을 관찰(계약 v1 JSON). 카메라가 꺼져 있으면 null — 요청에 싣지 않는다.
     * 지난 턴 이후 본 것을 꺼낸다. 여러 사람이 보이는 중이면 `status.multiple_people` 하나뿐이다.
     */
    fun observationForTurn(): String? {
        if (stateFlow.value != State.RUNNING) {
            clearObservations()
            return null
        }
        val now = SystemClock.elapsedRealtime()
        return synchronized(lock) {
            val since = multipleSince
            if (since != null) {
                ObservationContract.payload(cameraOn = true, drained = emptyList(), multiplePeopleFor = (now - since) / 1000.0)
            } else {
                ObservationContract.payload(cameraOn = true, drained = buffer.drainForTurn(now))
            }
        }
    }

    /**
     * 캐릭터가 먼저 반응할 행동 하나(계약 v1 JSON, 항목 하나). [keys] 에 있는 공개 열쇠 중 [maxAgeS] 초
     * 안에 본 가장 최근 것. 없거나 카메라가 꺼져 있으면 null. 꺼내지 않으므로 다음 턴에도 그대로 실린다.
     */
    fun reactionObservation(keys: Set<String>, maxAgeS: Double = 1.5): String? {
        if (stateFlow.value != State.RUNNING || keys.isEmpty()) return null
        val now = SystemClock.elapsedRealtime()
        val item = synchronized(lock) {
            if (multipleSince != null) return null
            buffer.peek(now).firstNotNullOfOrNull { drained ->
                ObservationContract.publicItem(drained)?.takeIf { it.key in keys && it.ago <= maxAgeS }
            }
        } ?: return null
        return ObservationContract.encode(listOf(item))
    }

    override fun close() {
        if (closed.getAndSet(true)) return
        stop()
        executor.execute {
            analyzer?.close()
            analyzer = null
        }
        executor.shutdown()
    }

    private fun clearObservations() = synchronized(lock) {
        buffer.reset()
        multipleSince = null
    }

    private fun loadAnalyzer(run: Int) {
        if (analyzer != null || analyzerFailed) {
            if (analyzerFailed) markUnavailableFromWorker(run)
            return
        }
        try {
            analyzer = FrameAnalyzer(appContext)
        } catch (error: Throwable) {
            analyzerFailed = true
            Log.w(TAG, "observation models failed to load", error)
            markUnavailableFromWorker(run)
        }
    }

    private fun resetRun(run: Int) {
        runGeneration = run
        tracker = ObservationTracker()
        startedAt = SystemClock.elapsedRealtime()
        nextFrameAt = 0L
        smooth = emptyMap()
        shapeHistory.clear()
        multiple = false
        lastMultipleAt = 0L
        lastEmitAt = 0L
        lastEmitKeys = emptyList()
    }

    private fun analyze(image: ImageProxy, run: Int) {
        try {
            if (generation.get() != run) return
            if (run != runGeneration) resetRun(run)
            val started = SystemClock.elapsedRealtime()
            if (started < nextFrameAt) return
            val frameAnalyzer = analyzer ?: return
            val bitmap = upright(image)
            val reading = try {
                frameAnalyzer.analyze(bitmap)
            } finally {
                bitmap.recycle()
            }
            val now = SystemClock.elapsedRealtime()
            val spent = now - started
            logTiming(now, spent)
            val interval = if (reading.personVisible) ACTIVE_INTERVAL_MS else IDLE_INTERVAL_MS
            nextFrameAt = started + maxOf(interval, minOf(MAX_INTERVAL_MS, (spent * 1.6).toLong()))
            if (generation.get() != run) return

            // 여러 사람: 분석을 멈추고 그 앞에 모은 것도 버린다. 한 사람으로 돌아와도 1초는 기다린다.
            if (reading.faceCount >= 2) {
                lastMultipleAt = now
                if (!multiple) {
                    multiple = true
                    synchronized(lock) {
                        multipleSince = now
                        buffer.reset()
                    }
                    multipleFlow.value = true
                }
                return
            }
            if (multiple) {
                if (now - lastMultipleAt < MULTIPLE_CLEAR_MS) return
                multiple = false
                synchronized(lock) { multipleSince = null }
                multipleFlow.value = false
            }
            observe(reading, frameAnalyzer, now)
        } catch (error: Exception) {
            Log.w(TAG, "frame analysis failed", error)
        } finally {
            image.close()
        }
    }

    private fun observe(reading: FrameReading, frameAnalyzer: FrameAnalyzer, now: Long) {
        val face = reading.face
        smooth = if (face == null) {
            emptyMap()
        } else if (smooth.isEmpty()) {
            face.probabilities
        } else {
            face.probabilities.mapValues { (k, v) -> (smooth[k] ?: v) * 0.6 + v * 0.4 }
        }
        shapeHistory.addLast(reading.hands.mapNotNull { it.shape })
        while (shapeHistory.size > 5) shapeHistory.removeFirst()
        val stable = HandRules.allShapes.filter { word -> shapeHistory.count { word in it } >= 3 }.toSet()

        val faceState = face?.let { f ->
            val eyesCovered = HandRules.covering(reading.hands, f.measure.eyesRect) >= COVER_JOINTS
            val mouthCovered = HandRules.covering(reading.hands, f.measure.mouthRect) >= COVER_JOINTS
            val on = frameAnalyzer.faceThresholds.filter { (word, t) -> (smooth[word] ?: 0.0) >= t }.keys.toMutableSet()
            if (eyesCovered) on.removeAll(setOf("eyes_closed", "frown"))
            if (mouthCovered) on.removeAll(setOf("smile", "mouth_open"))
            FaceState(f.measure, smooth, on, f.yaw, f.pitch, f.roll, eyesCovered, mouthCovered)
        }
        val time = (now - startedAt) / 1000.0
        val frame = FrameState(
            time = time,
            face = faceState,
            faceCount = reading.faceCount,
            hands = reading.hands,
            stableShapes = stable,
            brightness = reading.brightness,
            width = reading.width,
            height = reading.height,
            speaking = speaking.get(),
            body = reading.body,
            device = motion.current(),
            animals = reading.animals,
            scene = reading.scene,
            // 입이 손에 가려졌으면 혀를 묻지 않는다(iOS 와 같다).
            tongue = if (faceState?.mouthCovered == true) null else reading.tongue,
            tongueThreshold = reading.tongueThreshold,
        )
        val observed = tracker.observe(frame)
        val items = ArrayList<ObservationItem>()
        for (entry in observed) {
            val instant = entry.group == "방금"
            val detail = tracker.details[entry.key] ?: TrackerDetail()
            items.add(
                ObservationItem(
                    internalKey = entry.key,
                    duration = if (instant) 0.0 else tracker.seconds(entry.key, time),
                    observedAtMs = now,
                    event = instant,
                    detail = detail,
                ),
            )
            // 손 흔들기는 손 모양과 따로, 한 번만 보내는 사건으로 낸다.
            val hand = detail.hand
            if (hand != null && hand.waving) {
                items.add(
                    ObservationItem(
                        internalKey = "hand-wave-" + hand.side.ifEmpty { "?" },
                        duration = 0.0,
                        observedAtMs = now,
                        event = true,
                        detail = detail.copy(weak = false),
                    ),
                )
            }
        }
        if (items.isEmpty()) return
        val keys = items.map { it.internalKey }.sorted()
        if (keys == lastEmitKeys && now - lastEmitAt < EMIT_INTERVAL_MS) return
        lastEmitKeys = keys
        lastEmitAt = now
        synchronized(lock) { items.forEach(buffer::ingest) }
    }

    /** 10초마다 평균 처리 시간을 남긴다(내용 없이 숫자만). 실제 폰의 처리 비용을 보는 용도다. */
    private fun logTiming(now: Long, spent: Long) {
        if (statSince == 0L) statSince = now
        statFrames += 1
        statMs += spent
        if (now - statSince < 10_000L) return
        Log.i(TAG, "analysis frames=$statFrames avg_ms=${statMs / statFrames} over_s=${(now - statSince) / 1000}")
        statFrames = 0
        statMs = 0
        statSince = now
    }

    /** 센서 방향을 바로 세운 사본. 거울상으로 뒤집지 않는다(iOS 분석 프레임과 같다). */
    private fun upright(image: ImageProxy): Bitmap {
        val source = image.toBitmap()
        val degrees = image.imageInfo.rotationDegrees
        if (degrees == 0) return source
        val matrix = Matrix().apply { postRotate(degrees.toFloat()) }
        val rotated = Bitmap.createBitmap(source, 0, 0, source.width, source.height, matrix, true)
        if (rotated !== source) source.recycle()
        return rotated
    }

    private fun markUnavailableFromWorker(run: Int) {
        ContextCompat.getMainExecutor(appContext).execute { markUnavailable(run, null) }
    }

    private fun markUnavailable(run: Int, error: Exception?) {
        if (error != null) Log.w(TAG, "camera unavailable", error)
        if (generation.get() != run || !isOn) return
        generation.incrementAndGet()
        stateFlow.value = State.UNAVAILABLE
        multipleFlow.value = false
        clearObservations()
        motion.stop()
        provider?.unbindAll()
    }

    private companion object {
        const val TAG = "doki.camera"
        const val ACTIVE_INTERVAL_MS = 100L
        const val IDLE_INTERVAL_MS = 330L
        const val MAX_INTERVAL_MS = 500L
        const val MULTIPLE_CLEAR_MS = 1_000L
        const val EMIT_INTERVAL_MS = 500L
        const val COVER_JOINTS = 3
    }
}
