package com.dokilabs.android.call

import com.dokilabs.android.BuildConfig
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONObject
import java.util.concurrent.TimeUnit

/**
 * streaming-gateway 창구. iOS `RtcVoiceSession.swift` / 웹 `rtcVoiceSession.ts` 와 같은 계약이다.
 *
 * 시그널링이 HTTP 다섯 개뿐이다 — WebSocket 도 ICE trickle 도 없고, offer 를 한 번 보내면
 * answer 가 바로 온다. 그래서 이 파일이 이렇게 짧다.
 *
 *   GET    /api/config              어느 인스턴스에 붙고 어떤 ICE 를 쓸지
 *   POST   /api/session             { sdp, type:"offer", client_id } → { sdp, session_id }
 *   DELETE /api/session/{id}        종료
 *   POST   /api/session/{id}/flush  끼어들기(하던 말을 끊는다)
 *   GET    /api/sessions            지금 말하고 있는지(busy)
 *
 * 주소는 `BuildConfig.GATEWAY_BASE_URL` 이다. 배포에서는 별도 호스트가 아니라
 * `https://shl0501.store/gateway` — gw. 서브도메인은 DNS 에 없다.
 */
class GatewayClient(
    private val baseUrl: String = BuildConfig.GATEWAY_BASE_URL.trimEnd('/'),
) {
    private val client = OkHttpClient.Builder()
        .connectTimeout(10, TimeUnit.SECONDS)
        .readTimeout(15, TimeUnit.SECONDS)
        .build()

    private val json = "application/json; charset=utf-8".toMediaType()

    data class IceServer(val urls: List<String>, val username: String?, val credential: String?)

    data class Config(
        val iceServers: List<IceServer>,
        /** true 면 릴레이(TURN)만 쓴다. 게이트웨이가 그렇게 배정했으면 따른다. */
        val forceRelay: Boolean,
    )

    data class SessionAnswer(val sdp: String, val sessionId: String)

    suspend fun fetchConfig(): Config = withContext(Dispatchers.IO) {
        val body = get("/api/config") ?: error("게이트웨이 설정을 받지 못했습니다.")
        val root = JSONObject(body)
        val array = root.optJSONArray("ice_servers")
        val servers = buildList {
            for (i in 0 until (array?.length() ?: 0)) {
                val row = array!!.optJSONObject(i) ?: continue
                // urls 는 문자열 하나이거나 배열이다. 둘 다 온다.
                val urls = row.optJSONArray("urls")?.let { list ->
                    (0 until list.length()).mapNotNull { list.optString(it).takeIf(String::isNotBlank) }
                } ?: listOfNotNull(row.optString("urls").takeIf(String::isNotBlank))
                if (urls.isEmpty()) continue
                add(
                    IceServer(
                        urls = urls,
                        username = row.optString("username").takeIf(String::isNotBlank),
                        credential = row.optString("credential").takeIf(String::isNotBlank),
                    ),
                )
            }
        }
        Config(iceServers = servers, forceRelay = root.optBoolean("force_relay", false))
    }

    suspend fun openSession(sdp: String, clientId: String): SessionAnswer = withContext(Dispatchers.IO) {
        val payload = JSONObject()
            .put("sdp", sdp)
            .put("type", "offer")
            .put("client_id", clientId)
        val body = post("/api/session", payload.toString()) ?: error("세션을 열지 못했습니다.")
        val root = JSONObject(body)
        val answer = root.optString("sdp").takeIf(String::isNotBlank)
        val sessionId = root.optString("session_id").takeIf(String::isNotBlank)
        if (answer == null || sessionId == null) error("answer 형식 오류")
        SessionAnswer(answer, sessionId)
    }

    /** 종료는 best-effort 다. 안 보내도 서버가 결국 정리하지만, 보내면 인스턴스가 즉시 풀린다. */
    suspend fun closeSession(sessionId: String) = withContext(Dispatchers.IO) {
        runCatching {
            client.newCall(Request.Builder().url("$baseUrl/api/session/$sessionId").delete().build())
                .execute().close()
        }
        Unit
    }

    /** 끼어들기 — 캐릭터가 하던 말을 끊는다. */
    suspend fun flush(sessionId: String) = withContext(Dispatchers.IO) {
        runCatching { post("/api/session/$sessionId/flush", "{}") }
        Unit
    }

    /** 지금 이 세션이 말하고 있는가. 립싱크 클립을 언제 멈출지 판단하는 데 쓴다. */
    suspend fun isBusy(sessionId: String): Boolean = withContext(Dispatchers.IO) {
        val body = get("/api/sessions") ?: return@withContext false
        val sessions = JSONObject(body).optJSONArray("sessions") ?: return@withContext false
        for (i in 0 until sessions.length()) {
            val row = sessions.optJSONObject(i) ?: continue
            if (row.optString("session_id") == sessionId) {
                return@withContext row.optBoolean("busy", false) ||
                    row.optDouble("remaining", 0.0) > 0.0
            }
        }
        false
    }

    private fun get(path: String): String? = runCatching {
        client.newCall(Request.Builder().url("$baseUrl$path").get().build()).execute().use { res ->
            if (!res.isSuccessful) null else res.body?.string()
        }
    }.getOrNull()

    private fun post(path: String, body: String): String? = runCatching {
        val request = Request.Builder().url("$baseUrl$path").post(body.toRequestBody(json)).build()
        client.newCall(request).execute().use { res ->
            if (!res.isSuccessful) null else res.body?.string()
        }
    }.getOrNull()
}
