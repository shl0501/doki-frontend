package com.dokilabs.android.push

import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.*
import com.dokilabs.android.data.DokiCharacter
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
) {
    val scope = rememberCoroutineScope()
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
    LaunchedEffect(payload) {
        while (payload.isValid()) delay(500)
        expired = true
    }
    AlertDialog(
        onDismissRequest = { if (!busy) onClose() },
        title = { Text(character?.let { "${it.name}의 모닝콜" } ?: "모닝콜") },
        text = { Text(when { expired -> "모닝콜 수신 시간이 지났어요."; error != null -> error!!; busy -> "연결을 준비하고 있어요."; else -> "전화를 받을까요?" }) },
        confirmButton = {
            TextButton(enabled = !busy && !expired && character != null, onClick = {
                scope.launch {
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
            }) { Text("받기") }
        },
        dismissButton = {
            if (error != null && !expired) TextButton(enabled = !busy, onClick = { retry++ }) { Text("다시 확인") }
            TextButton(enabled = !busy && !expired && character != null, onClick = {
                scope.launch {
                    busy = true
                    try { action("decline"); if (sameSession()) onClose() }
                    catch (cancel: kotlinx.coroutines.CancellationException) { throw cancel }
                    catch (_: Exception) { error = "거절하지 못했어요. 다시 시도해 주세요." }
                    finally { busy = false }
                }
            }) { Text("거절") }
            TextButton(enabled = !busy, onClick = onClose) { Text("닫기") }
        },
    )
}
