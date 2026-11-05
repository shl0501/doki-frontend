package com.dokilabs.android.push

import com.dokilabs.android.data.LocaleStore
import android.os.VibrationEffect
import android.os.Vibrator
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Call
import androidx.compose.material.icons.filled.CallEnd
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import coil.compose.AsyncImage
import com.dokilabs.android.data.DokiCharacter
import com.dokilabs.android.data.MorningCallBackground
import com.dokilabs.android.data.MorningCallRinging
import com.dokilabs.android.network.DokiApiClient
import com.dokilabs.android.network.DokiSession
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONObject

@Composable
fun MorningCallIncomingDialog(
    payload: MorningCallPayload,
    bearer: String,
    onAccepted: suspend (DokiCharacter, Int) -> Unit,
    onClose: () -> Unit,
    /** 잠금 화면 수신 화면은 알림이 이미 울리고 있어 직접 진동하지 않는다. */
    vibrate: Boolean = true,
    /** 있으면 '수신'이 수락 대신 이걸 부른다. */
    onAnswer: (() -> Unit)? = null,
    /** 잠금 화면에서 이미 '수신'을 눌렀다. 캐릭터를 불러오면 바로 수락한다. */
    autoAccept: Boolean = false,
) {
    val scope = rememberCoroutineScope()
    val context = LocalContext.current
    val api = remember(bearer) { DokiApiClient(tokenProvider = { bearer }) }
    var character by remember(payload, bearer) { mutableStateOf<DokiCharacter?>(null) }
    var busy by remember { mutableStateOf(false) }
    var error by remember(payload, bearer) { mutableStateOf<String?>(null) }
    // 잠금 화면에서 이미 수락하고 넘어온 회차는 만료 시각을 보지 않는다(서버가 같은 통화를 돌려준다).
    var expired by remember { mutableStateOf(!autoAccept && !payload.isValid()) }
    var retry by remember { mutableIntStateOf(0) }
    fun sameSession() = DokiSession.isMember && DokiSession.accessToken == bearer
    suspend fun action(name: String): String = withContext(Dispatchers.IO) {
        check(sameSession())
        api.post("/api/v1/morning-calls/${payload.occurrenceId}/$name")
    }
    LaunchedEffect(payload, bearer, retry) {
        busy = true
        error = null
        try {
            val loaded = withContext(Dispatchers.IO) {
                val detail = JSONObject(api.get("/api/v1/morning-calls/${payload.occurrenceId}"))
                check(detail.getLong("character_id").toString() == payload.characterId)
                val status = detail.getString("status")
                check(status in setOf("pending", "accepted"))
                check(status == "accepted" || java.time.Instant.parse(detail.getString("expires_at")).isAfter(java.time.Instant.now()))
                api.post("/api/v1/morning-calls/${payload.occurrenceId}/received")
                val row = JSONObject(api.get("/api/v1/characters/${payload.characterId}"))
                DokiCharacter(id = payload.characterId, name = row.optString("name"),
                    handle = row.optString("handle"), description = row.optString("description"),
                    followers = "", posts = 0, online = true, hue = .1f,
                    stage = row.optInt("stage", 3), imageUrl = row.optString("image_url").takeIf { it.isNotBlank() },
                    partner = com.dokilabs.android.data.Partner.fromWire(row.optString("partner")))
            }
            if (sameSession()) character = loaded
        } catch (cancel: kotlinx.coroutines.CancellationException) { throw cancel }
        catch (_: Exception) { error = LocaleStore.text("모닝콜을 확인하지 못했어요. 예약한 계정인지 확인하거나 다시 시도해 주세요.", "Couldn't load the wake-up call. Make sure you're on the account that booked it, or try again.") }
        finally { busy = false }
    }
    suspend fun accept() {
        if (busy) return
        busy = true
        try {
            val call = JSONObject(action("accept"))
            check(call.getString("status") == "active")
            val id = call.getInt("call_id")
            check(id > 0 && sameSession())
            onAccepted(character!!, id)
        } catch (cancel: kotlinx.coroutines.CancellationException) { throw cancel }
        catch (_: Exception) { error = LocaleStore.text("연결하지 못했어요. 다시 시도해 주세요.", "Couldn't connect. Please try again.") }
        finally { busy = false }
    }
    // 잠금 화면에서 '수신'을 누르고 넘어왔다. 같은 버튼을 두 번 누르게 하지 않는다.
    var autoAccepted by remember(payload) { mutableStateOf(false) }
    LaunchedEffect(character, busy) {
        if (autoAccept && !autoAccepted && character != null && !busy && !expired) {
            autoAccepted = true
            accept()
        }
    }
    LaunchedEffect(payload) {
        if (autoAccept) return@LaunchedEffect
        while (payload.isValid()) delay(500)
        expired = true
    }
    LaunchedEffect(expired, busy) { if (expired && !busy) onClose() }
    // 받거나 거절하거나 만료될 때까지 끊기지 않고 진동한다. 반복 파형 하나를 걸어 두고
    // 상태가 바뀌거나 화면이 사라지면(onDispose) 끈다 — 끄지 않으면 통화 중에도 계속 울린다.
    val ringing = vibrate && !expired && !busy && error == null
    DisposableEffect(payload, ringing) {
        val vibrator = context.getSystemService(Vibrator::class.java)
        if (ringing) vibrator?.vibrate(VibrationEffect.createWaveform(MorningCallRinging.PATTERN, MorningCallRinging.REPEAT_FROM))
        onDispose { if (ringing) vibrator?.cancel() }
    }
    val member = remember(bearer) { MorningCallBackground.memberKey(bearer) }
    var backdrop by remember(payload, member) { mutableStateOf<android.graphics.Bitmap?>(null) }
    LaunchedEffect(payload, member) {
        backdrop = withContext(Dispatchers.IO) { MorningCallBackground.load(context, payload.characterId, member) }
    }
    // 수신 화면은 배경 + 이름 + 받기·거절뿐이다(디자인 시안 '모닝콜 수신'). 배경은 회원이 고른
    // 사진, 없으면 캐릭터 사진을 화면 가득 깐다. 창이 시스템 바 아래까지 그려지게 하고(decorFitsSystemWindows
    // = false) 글자·버튼만 시스템 바를 피한다 — 그러지 않으면 버튼이 내비게이션 바에 걸려 잘린다.
    Dialog(
        onDismissRequest = {},
        properties = DialogProperties(
            usePlatformDefaultWidth = false,
            dismissOnBackPress = false,
            dismissOnClickOutside = false,
            decorFitsSystemWindows = false,
        ),
    ) {
        Box(Modifier.fillMaxSize().background(Color(0xFF10151F))) {
            val photo = character?.imageUrl
            when {
                backdrop != null -> Image(backdrop!!.asImageBitmap(), null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
                photo != null -> AsyncImage(model = photo, contentDescription = null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
            }
            // 흰 글자와 버튼이 어떤 사진 위에서도 읽히게 위·아래를 어둡게 깐다.
            Box(Modifier.fillMaxSize().background(Brush.verticalGradient(listOf(
                Color.Black.copy(alpha = .6f), Color.Black.copy(alpha = .1f), Color.Black.copy(alpha = .1f), Color.Black.copy(alpha = .7f)))))
            Column(
                Modifier.fillMaxSize().systemBarsPadding().padding(horizontal = 28.dp).padding(top = 64.dp, bottom = 40.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.SpaceBetween,
            ) {
                Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text(LocaleStore.text("모닝콜", "Morning call"), color = Color.White.copy(alpha = 0.8f), fontSize = 16.sp)
                    Text(character?.name ?: "", color = Color.White, fontSize = 40.sp, fontWeight = FontWeight.Bold)
                    if (busy) CircularProgressIndicator(color = Color.White, modifier = Modifier.padding(top = 12.dp))
                    if (error != null) {
                        Text(error!!, color = Color(0xFFFFB4AB), textAlign = TextAlign.Center)
                        TextButton(onClick = { retry++ }) { Text(LocaleStore.text("다시 확인", "Check again"), color = Color.White) }
                    }
                }
                val enabled = !busy && !expired && character != null
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceEvenly) {
                    MorningCallRoundButton(LocaleStore.text("거절", "Decline"), Icons.Default.CallEnd, Color(0xFFE5484D), enabled) {
                        scope.launch {
                            busy = true
                            try { action("decline"); if (sameSession()) onClose() }
                            catch (cancel: kotlinx.coroutines.CancellationException) { throw cancel }
                            catch (_: Exception) { error = LocaleStore.text("거절하지 못했어요. 다시 시도해 주세요.", "Couldn't decline. Please try again.") }
                            finally { busy = false }
                        }
                    }
                    MorningCallRoundButton(LocaleStore.text("받기", "Answer"), Icons.Default.Call, Color(0xFF30C26B), enabled) {
                        if (onAnswer != null) onAnswer() else scope.launch { accept() }
                    }
                }
            }
        }
    }
}

/** 전화 앱처럼 둥근 버튼 아래에 글자를 둔다. */
@Composable
private fun MorningCallRoundButton(label: String, icon: ImageVector, color: Color, enabled: Boolean, onClick: () -> Unit) {
    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Box(
            Modifier.size(76.dp).background(if (enabled) color else color.copy(alpha = .45f), CircleShape)
                .clickable(enabled = enabled, role = Role.Button, onClickLabel = label, onClick = onClick),
            contentAlignment = Alignment.Center,
        ) { Icon(icon, contentDescription = label, tint = Color.White, modifier = Modifier.size(34.dp)) }
        Text(label, color = Color.White, fontSize = 14.sp)
    }
}
