package com.dokilabs.android

import android.content.Context
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Videocam
import androidx.compose.material.icons.filled.VideocamOff
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Stable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.core.content.ContextCompat
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import com.dokilabs.android.data.LocaleStore
import com.dokilabs.android.data.RemoteConfig
import com.dokilabs.android.observation.CallCameraObserver
import com.dokilabs.android.ui.DokiColors

/*
 * 통화 카메라 관찰(iOS CallCameraObserver·VideoCallView.cameraToggle). 표정·손짓을 폰 안에서만 읽어
 * 다음 사용자 턴에 열쇠만 싣는다. 통화 화면(VideoCallScreen)이 DEX 메서드 한도에 닿아 있어 상태·대화상자·
 * 버튼·내 화면을 이 파일에 둔다 — 그쪽에는 rememberCallCamera 와 호출 몇 줄만 남긴다.
 */

/** 통화 화면이 쥐는 카메라 상태. */
@Stable
class CallCameraController internal constructor(
    /** 버튼을 띄울지. 분류기가 아직 시험 모델이라 서버 설정 `android.call.camera_observation` 이나 디버그 빌드에서만. */
    val enabled: Boolean,
    internal val observer: CallCameraObserver,
    private val context: Context,
    private val requestPermission: () -> Unit,
    private val startNow: () -> Unit,
) {
    internal var showNotice by mutableStateOf(false)

    fun toggle() {
        when {
            observer.isOn -> observer.stop()
            // 처음 한 번은 무엇을 하는지 먼저 알린다. 켜기를 누른 뒤에 권한을 묻는다.
            !CallCameraNotice.accepted(context) -> showNotice = true
            else -> start()
        }
    }

    internal fun acceptNotice() {
        CallCameraNotice.accept(context)
        showNotice = false
        start()
    }

    private fun start() {
        val granted = ContextCompat.checkSelfPermission(context, android.Manifest.permission.CAMERA) ==
            android.content.pm.PackageManager.PERMISSION_GRANTED
        if (granted) startNow() else requestPermission()
    }

    fun stop() = observer.stop()

    /** 이번 턴에 실을 관찰(관찰 계약 v1 JSON). 카메라가 꺼져 있으면 null. */
    fun observationForTurn(): String? = observer.observationForTurn()
}

@Composable
fun rememberCallCamera(speaking: Boolean): CallCameraController {
    val context = LocalContext.current
    val owner = LocalLifecycleOwner.current
    val observer = remember { CallCameraObserver(context) }
    // 권한 결과와 상관없이 start 가 다시 확인한다 — 거부면 DENIED 로 바뀌어 안내가 뜬다.
    val permission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) {
        observer.start(owner)
    }
    val controller = remember(observer) {
        CallCameraController(
            enabled = BuildConfig.DEBUG || RemoteConfig.current.androidCallCameraObservation,
            observer = observer,
            context = context.applicationContext,
            requestPermission = { permission.launch(android.Manifest.permission.CAMERA) },
            startNow = { observer.start(owner) },
        )
    }
    DisposableEffect(owner) {
        // 배경으로 가면 끈다. 돌아와도 저절로 켜지지 않는다 — 사용자가 다시 켠다(iOS 와 같다).
        val lifecycle = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_STOP) observer.stop()
        }
        owner.lifecycle.addObserver(lifecycle)
        onDispose {
            owner.lifecycle.removeObserver(lifecycle)
            observer.close()
        }
    }
    LaunchedEffect(speaking) { observer.setSpeaking(speaking) }
    return controller
}

/** 처음 켤 때 안내, 권한 거부, 카메라 사용 불가. */
@Composable
fun CallCameraDialogs(controller: CallCameraController) {
    val state by controller.observer.state.collectAsState()
    if (controller.showNotice) {
        AlertDialog(
            onDismissRequest = { controller.showNotice = false },
            text = {
                Text(LocaleStore.text(
                    "표정과 손짓을 폰 안에서만 읽어요. 화면은 저장하거나 어디에도 보내지 않아요.",
                    "Your expressions and gestures are read only on this phone. The camera image is never saved or sent anywhere.",
                ))
            },
            confirmButton = {
                TextButton(onClick = { controller.acceptNotice() }) { Text(LocaleStore.text("켜기", "Turn on")) }
            },
            dismissButton = {
                TextButton(onClick = { controller.showNotice = false }) { Text(LocaleStore.text("취소", "Cancel")) }
            },
        )
    }
    val context = LocalContext.current
    if (state == CallCameraObserver.State.DENIED) {
        AlertDialog(
            onDismissRequest = { controller.observer.acknowledgeProblem() },
            text = {
                Text(LocaleStore.text(
                    "카메라 권한이 꺼져 있어요. 설정에서 카메라를 허용하면 표정과 손짓을 읽을 수 있어요.",
                    "Camera access is off. Allow the camera in Settings to read expressions and gestures.",
                ))
            },
            confirmButton = {
                TextButton(onClick = {
                    controller.observer.acknowledgeProblem()
                    openAppSettings(context)
                }) { Text(LocaleStore.text("설정 열기", "Open Settings")) }
            },
            dismissButton = {
                TextButton(onClick = { controller.observer.acknowledgeProblem() }) { Text(LocaleStore.text("닫기", "Close")) }
            },
        )
    }
    if (state == CallCameraObserver.State.UNAVAILABLE) {
        AlertDialog(
            onDismissRequest = { controller.observer.acknowledgeProblem() },
            text = { Text(LocaleStore.text("카메라를 켜지 못했어요.", "Couldn't turn on the camera.")) },
            confirmButton = {
                TextButton(onClick = { controller.observer.acknowledgeProblem() }) { Text(LocaleStore.text("닫기", "Close")) }
            },
        )
    }
}

/** 카메라 켜기·끄기(iOS `cameraToggle`). 마이크 상태 옆에 같은 모양으로 둔다. */
@Composable
fun CallCameraToggle(controller: CallCameraController) {
    if (!controller.enabled) return
    val state by controller.observer.state.collectAsState()
    val on = state == CallCameraObserver.State.STARTING || state == CallCameraObserver.State.RUNNING
    val tint = if (on) DokiColors.RomancePink else Color.White.copy(alpha = 0.85f)
    Row(
        Modifier
            .height(30.dp)
            .clip(CircleShape)
            .background(Color.Black.copy(alpha = 0.5f))
            .border(1.dp, if (on) DokiColors.RomancePink.copy(alpha = 0.45f) else Color.White.copy(alpha = 0.14f), CircleShape)
            .clickable { controller.toggle() }
            .padding(horizontal = 11.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Icon(if (on) Icons.Default.Videocam else Icons.Default.VideocamOff, null, tint = tint, modifier = Modifier.size(12.dp))
        Text(
            if (on) LocaleStore.text("카메라 끄기", "Camera off") else LocaleStore.text("카메라 켜기", "Camera on"),
            color = tint,
            fontSize = 12.sp,
            fontWeight = FontWeight.SemiBold,
        )
    }
}

/**
 * 내 카메라 화면(셀프 뷰). 영상은 이 화면과 폰 안의 분석에만 쓰인다.
 * 오른쪽 위 X 로 끈다. 여러 사람이 보이면 읽기를 멈췄다고 알린다.
 */
@Composable
fun CallCameraSelfView(controller: CallCameraController, modifier: Modifier = Modifier) {
    if (!controller.enabled) return
    val state by controller.observer.state.collectAsState()
    val multiplePeople by controller.observer.multiplePeople.collectAsState()
    if (state != CallCameraObserver.State.STARTING && state != CallCameraObserver.State.RUNNING) return
    val observer = controller.observer
    val shape = RoundedCornerShape(14.dp)
    Box(
        modifier
            .size(width = 88.dp, height = 118.dp)
            .clip(shape)
            .background(Color.Black)
            .border(1.dp, Color.White.copy(alpha = 0.25f), shape),
    ) {
        AndroidView(
            factory = { viewContext ->
                androidx.camera.view.PreviewView(viewContext).apply {
                    // 둥근 모서리로 자르려면 TextureView 로 그려야 한다.
                    implementationMode = androidx.camera.view.PreviewView.ImplementationMode.COMPATIBLE
                    scaleType = androidx.camera.view.PreviewView.ScaleType.FILL_CENTER
                    observer.preview.setSurfaceProvider(surfaceProvider)
                }
            },
            onRelease = { observer.preview.setSurfaceProvider(null) },
            modifier = Modifier.fillMaxSize(),
        )
        if (multiplePeople) {
            Text(
                LocaleStore.text("여러 명이 보여요", "Several people"),
                color = Color.White,
                fontSize = 10.sp,
                fontWeight = FontWeight.Bold,
                textAlign = TextAlign.Center,
                modifier = Modifier
                    .align(Alignment.BottomCenter)
                    .fillMaxWidth()
                    .background(Color.Black.copy(alpha = 0.6f))
                    .padding(vertical = 4.dp),
            )
        }
        Box(
            Modifier
                .align(Alignment.TopEnd)
                .padding(4.dp)
                .size(22.dp)
                .clip(CircleShape)
                .background(Color.Black.copy(alpha = 0.55f))
                .clickable { observer.stop() },
            contentAlignment = Alignment.Center,
        ) {
            Icon(Icons.Default.Close, LocaleStore.text("카메라 끄기", "Turn camera off"), tint = Color.White, modifier = Modifier.size(13.dp))
        }
    }
}

/** 통화 카메라 안내('폰 안에서만 읽어요')를 본 적이 있는가. 처음 켤 때 한 번만 묻는다. */
private object CallCameraNotice {
    private const val PREFS = "call_camera"
    private const val KEY = "on_device_notice_accepted"

    fun accepted(context: Context): Boolean =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getBoolean(KEY, false)

    fun accept(context: Context) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putBoolean(KEY, true).apply()
    }
}

/**
 * 사용자 행동을 보고 캐릭터가 먼저 한마디 건네기(서버 `call.reaction.*`). 카메라가 켜져 있고, 통화가
 * [quiet] 인 채로 `quiet_seconds` 가 지났고, 반응할 행동(`call.reaction.keys`)이 방금 보였을 때만 묻는다.
 * 간격·스테이지 횟수는 서버가 센다 — 여기서는 간격만 미리 걸러 헛요청을 줄인다. 거절은 조용히 넘긴다.
 * 턴을 쓰지 않는다. 받은 토큰은 [onReaction] 쪽이 다음 발화의 asides 로 싣는다.
 */
@Composable
fun CallReactionLoop(
    controller: CallCameraController,
    callId: Int?,
    quiet: () -> Boolean,
    userBusy: () -> Boolean,
    ttsClientId: () -> String?,
    request: suspend (callId: Int, observation: String, ttsClientId: String?) -> com.dokilabs.android.network.DokiRepository.CallReaction?,
    onReaction: (com.dokilabs.android.network.DokiRepository.CallReaction) -> Unit,
) {
    // 화면이 다시 그려질 때마다 바뀌는 값(남은 턴 등)을 늘 새로 읽는다.
    val isQuiet by androidx.compose.runtime.rememberUpdatedState(quiet)
    val isUserBusy by androidx.compose.runtime.rememberUpdatedState(userBusy)
    val currentTts by androidx.compose.runtime.rememberUpdatedState(ttsClientId)
    val deliver by androidx.compose.runtime.rememberUpdatedState(onReaction)
    LaunchedEffect(callId) {
        val id = callId ?: return@LaunchedEffect
        var quietSince = 0L
        var lastAttempt = 0L
        var exhausted = false
        while (!exhausted) {
            kotlinx.coroutines.delay(500)
            val config = RemoteConfig.current
            if (!config.callReactionEnabled || !controller.observer.isOn) continue
            val now = android.os.SystemClock.elapsedRealtime()
            if (!isQuiet()) {
                quietSince = 0L
                continue
            }
            if (quietSince == 0L) quietSince = now
            if (now - quietSince < config.callReactionQuietSeconds * 1000L) continue
            if (lastAttempt != 0L && now - lastAttempt < config.callReactionMinIntervalSeconds * 1000L) continue
            val observation = controller.observer.reactionObservation(config.callReactionKeys) ?: continue
            lastAttempt = now
            val reaction = request(id, observation, currentTts()) ?: continue
            // 답을 기다리는 사이 사용자가 말을 시작했으면 늦은 말이다 — 띄우지 않는다.
            // (캐릭터 목소리는 응답보다 먼저 올 수 있어 여기서는 사용자 쪽만 본다.)
            if (isUserBusy()) continue
            deliver(reaction)
            if (reaction.remaining == 0) exhausted = true
        }
    }
}
