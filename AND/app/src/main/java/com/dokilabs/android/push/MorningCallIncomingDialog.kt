package com.dokilabs.android.push

import android.os.VibrationEffect
import android.os.Vibrator
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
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
    /** 있으면 '수신'이 수락 대신 이걸 부른다(잠금 화면 → 잠금 해제 → MainActivity 로 넘김). */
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
    var expired by remember { mutableStateOf(!payload.isValid()) }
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
                check(detail.getString("status") in setOf("pending", "accepted"))
                check(java.time.Instant.parse(detail.getString("expires_at")).isAfter(java.time.Instant.now()))
                api.post("/api/v1/morning-calls/${payload.occurrenceId}/received")
                val row = JSONObject(api.get("/api/v1/characters/${payload.characterId}"))
                DokiCharacter(id = payload.characterId, name = row.optString("name"),
                    handle = row.optString("handle"), description = row.optString("description"),
                    followers = "", posts = 0, online = true, hue = .1f,
                    stage = row.optInt("stage", 3), imageUrl = row.optString("image_url").takeIf { it.isNotBlank() })
            }
            if (sameSession()) character = loaded
        } catch (cancel: kotlinx.coroutines.CancellationException) { throw cancel }
        catch (_: Exception) { error = "모닝콜을 확인하지 못했어요. 예약한 계정인지 확인하거나 다시 시도해 주세요." }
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
        catch (_: Exception) { error = "연결하지 못했어요. 다시 시도해 주세요." }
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
    Dialog(
        onDismissRequest = {},
        properties = DialogProperties(usePlatformDefaultWidth = false, dismissOnBackPress = false, dismissOnClickOutside = false),
    ) {
        Box(Modifier.fillMaxSize().background(Color(0xFF10151F))) {
            backdrop?.let { image ->
                Image(image.asImageBitmap(), null, contentScale = ContentScale.Crop, modifier = Modifier.fillMaxSize())
                // 흰 글자와 버튼이 어떤 사진 위에서도 읽히게 어둡게 깐다.
                Box(Modifier.fillMaxSize().background(Brush.verticalGradient(listOf(
                    Color.Black.copy(alpha = .55f), Color.Black.copy(alpha = .25f), Color.Black.copy(alpha = .65f)))))
            }
            Column(
                Modifier.fillMaxSize().padding(horizontal = 28.dp, vertical = 72.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.SpaceBetween,
            ) {
                Text("모닝콜", color = Color.White.copy(alpha = 0.7f), fontSize = 16.sp)
                Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(18.dp)) {
                    Box(Modifier.size(124.dp).background(Color(0xFF263647), CircleShape), contentAlignment = Alignment.Center) {
                        Text(character?.name?.take(1) ?: "☀", color = Color.White, fontSize = 54.sp, fontWeight = FontWeight.Bold)
                    }
                    Text(character?.name ?: "모닝콜", color = Color.White, fontSize = 28.sp, fontWeight = FontWeight.Bold)
                    Text("전화가 왔어요", color = Color.White.copy(alpha = 0.72f), fontSize = 16.sp)
                    if (busy) CircularProgressIndicator(color = Color.White)
                    if (error != null) {
                        Text(error!!, color = Color(0xFFFFB4AB), textAlign = TextAlign.Center)
                        TextButton(onClick = { retry++ }) { Text("다시 확인") }
                    }
                }
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceEvenly) {
                    Button(enabled = !busy && !expired && character != null, onClick = {
                        scope.launch {
                            busy = true
                            try { action("decline"); if (sameSession()) onClose() }
                            catch (cancel: kotlinx.coroutines.CancellationException) { throw cancel }
                            catch (_: Exception) { error = "거절하지 못했어요. 다시 시도해 주세요." }
                            finally { busy = false }
                        }
                    }, colors = ButtonDefaults.buttonColors(containerColor = Color(0xFFD94A50))) { Text("거부") }
                    Button(enabled = !busy && !expired && character != null, onClick = {
                        if (onAnswer != null) onAnswer() else scope.launch { accept() }
                    }, colors = ButtonDefaults.buttonColors(containerColor = Color(0xFF32A86D))) { Text("수신") }
                }
            }
        }
    }
}
