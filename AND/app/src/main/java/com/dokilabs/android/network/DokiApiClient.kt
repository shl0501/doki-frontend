package com.dokilabs.android.network

import com.dokilabs.android.BuildConfig
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.HttpUrl.Companion.toHttpUrl
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import java.io.IOException
import java.time.Duration

class DokiApiClient(
    private val baseUrl: String = BuildConfig.API_BASE_URL,
    private val tokenProvider: () -> String? = { null },
) {
    private val json = "application/json; charset=utf-8".toMediaType()
    private val client = OkHttpClient.Builder()
        // 서버가 안드로이드 요청을 알아보는 표식. 특별행동은 웹과 같게, iOS 와 다르게 내려온다.
        // 요청이 직접 플랫폼 헤더를 달았으면 그 값을 둔다.
        .addInterceptor { chain ->
            val request = chain.request()
            chain.proceed(
                if (request.header(CLIENT_PLATFORM_HEADER) != null) request
                else request.newBuilder().header(CLIENT_PLATFORM_HEADER, CLIENT_PLATFORM).build(),
            )
        }
        .callTimeout(Duration.ofSeconds(20))
        .connectTimeout(Duration.ofSeconds(10))
        .build()

    fun get(
        path: String,
        query: Map<String, String?> = emptyMap(),
        timeoutSeconds: Long? = null,
        headers: Map<String, String> = emptyMap(),
        timeoutMillis: Long? = null,
    ): String = execute("GET", path, query = query, timeoutSeconds = timeoutSeconds, headers = headers, timeoutMillis = timeoutMillis)

    /**
     * @param timeoutSeconds 이 요청만 다른 제한을 줄 때. 대화 한 턴이 7~12초라 기본 20초로는
     *   정상 응답이 잘린다(웹도 같은 이유로 60초를 쓴다).
     * @param timeoutMillis 초 단위로는 못 자르는 짧은 제한. 전체 예산에서 남은 시간만큼만
     *   기다려야 하는 요청(추천 답변 3초)에 쓴다. 둘 다 주면 이쪽이 이긴다.
     */
    fun post(
        path: String,
        body: String = "{}",
        timeoutSeconds: Long? = null,
        headers: Map<String, String> = emptyMap(),
        accessToken: String? = tokenProvider(),
        timeoutMillis: Long? = null,
    ): String = execute("POST", path, body, timeoutSeconds = timeoutSeconds, headers = headers, accessToken = accessToken, timeoutMillis = timeoutMillis)

    fun put(path: String, body: String): String = execute("PUT", path, body)

    fun patch(path: String, body: String, accessToken: String? = tokenProvider()): String =
        execute("PATCH", path, body, accessToken = accessToken)

    fun delete(path: String, body: String? = null): String = execute("DELETE", path, body)

    /**
     * SSE(text/event-stream) 를 줄 단위로 읽어 `(event, data)` 로 넘긴다.
     *
     * 프레임은 빈 줄로 끝난다:
     *   id: 1234
     *   event: sentence
     *   data: {...}
     *   <빈 줄>
     *
     * 한 턴이 길어서 callTimeout 을 끈다(0 = 무제한). 대신 읽기 타임아웃으로 죽은 연결을
     * 걷어낸다 — callTimeout 을 걸면 정상 스트림도 그 시점에 잘린다.
     */
    fun stream(
        path: String,
        body: String,
        onOpen: (turnId: String?) -> Unit = {},
        onEventID: (String) -> Unit = {},
        stopWhen: () -> Boolean = { false },
        onEvent: (event: String, data: String) -> Unit,
    ): String? = streamRequest(path, body, null, onOpen, onEventID, stopWhen, onEvent)

    /** 끊긴 POST 스트림의 durable 이벤트를 다시 읽는다. 호감도 칩 지연 복구에 쓴다. */
    fun streamGet(
        path: String,
        lastEventId: String? = null,
        onEventID: (String) -> Unit = {},
        stopWhen: () -> Boolean = { false },
        onEvent: (event: String, data: String) -> Unit,
    ): String? = streamRequest(path, null, lastEventId, {}, onEventID, stopWhen, onEvent)

    private fun streamRequest(
        path: String,
        body: String?,
        lastEventId: String?,
        onOpen: (turnId: String?) -> Unit,
        onEventID: (String) -> Unit,
        stopWhen: () -> Boolean,
        onEvent: (event: String, data: String) -> Unit,
    ): String? {
        val normalizedBase = baseUrl.trimEnd('/')
        val url = "$normalizedBase$path".toHttpUrl()
        val builder = Request.Builder().url(url)
            .header("Accept", "text/event-stream")
        lastEventId?.let { builder.header("Last-Event-ID", it) }
        if (url.host == "10.0.2.2") builder.header("Host", "127.0.0.1:${url.port}")
        tokenProvider()?.takeIf { it.isNotBlank() }?.let {
            builder.header("Authorization", "Bearer $it")
        }
        val streaming = client.newBuilder()
            .callTimeout(Duration.ZERO)
            .readTimeout(Duration.ofSeconds(60))
            .build()
        val request = if (body == null) builder.get().build() else builder.post(body.toRequestBody(json)).build()
        streaming.newCall(request).execute().use { response ->
            if (!response.isSuccessful) {
                val failure = "HTTP ${response.code}: ${response.body?.string().orEmpty()}"
                // 대화 스트림이 본인인증 잠금(403)으로 막혔으면 안내 시트를 띄운다.
                com.dokilabs.android.data.ContentLock.promptFromFailure(
                    failure, com.dokilabs.android.data.LockSubject.Character,
                )
                throw IOException(failure)
            }
            val turnId = response.header("X-Chat-Turn-ID")
            onOpen(turnId)
            val source = response.body?.source() ?: return turnId
            var event = "message"
            var eventID: String? = null
            val data = StringBuilder()
            while (true) {
                val line = source.readUtf8Line() ?: break
                when {
                    line.isEmpty() -> {
                        if (data.isNotEmpty()) {
                            onEvent(event, data.toString())
                            eventID?.let(onEventID)
                            // A turn can be complete while the server keeps the SSE socket open.
                            // Close it after both reply and assessment are durable so the UI unlocks.
                            if (stopWhen()) return turnId
                        }
                        event = "message"
                        eventID = null
                        data.setLength(0)
                    }
                    line.startsWith("event:") -> event = line.removePrefix("event:").trim()
                    line.startsWith("data:") -> data.append(line.removePrefix("data:").trim())
                    line.startsWith("id:") -> eventID = line.removePrefix("id:").trim().takeIf { it.isNotEmpty() }
                }
            }
            return turnId
        }
    }

    private fun execute(
        method: String,
        path: String,
        body: String? = null,
        query: Map<String, String?> = emptyMap(),
        timeoutSeconds: Long? = null,
        headers: Map<String, String> = emptyMap(),
        accessToken: String? = tokenProvider(),
        timeoutMillis: Long? = null,
    ): String {
        val normalizedBase = baseUrl.trimEnd('/')
        val normalizedPath = if (path.startsWith("/")) path else "/$path"
        val urlBuilder = "$normalizedBase$normalizedPath".toHttpUrl().newBuilder()
        query.forEach { (key, value) ->
            if (!value.isNullOrBlank()) {
                urlBuilder.addQueryParameter(key, value)
            }
        }
        val url = urlBuilder.build()
        val builder = Request.Builder().url(url)
        headers.forEach { (name, value) -> builder.header(name, value) }
        if (url.host == "10.0.2.2") {
            builder.header("Host", "127.0.0.1:${url.port}")
        }
        accessToken?.takeIf { it.isNotBlank() }?.let {
            builder.header("Authorization", "Bearer $it")
        }

        val request = when (method) {
            "GET" -> builder.get().build()
            "POST" -> builder.post((body ?: "{}").toRequestBody(json)).build()
            "PUT" -> builder.put((body ?: "{}").toRequestBody(json)).build()
            "PATCH" -> builder.patch((body ?: "{}").toRequestBody(json)).build()
            "DELETE" -> builder.delete(body?.toRequestBody(json)).build()
            else -> error("Unsupported method $method")
        }

        val timeout = timeoutMillis?.let { Duration.ofMillis(it.coerceAtLeast(1)) }
            ?: timeoutSeconds?.let { Duration.ofSeconds(it) }
        val caller = timeout
            ?.let { client.newBuilder().callTimeout(it).build() }
            ?: client
        caller.newCall(request).execute().use { response ->
            val responseBody = response.body?.string().orEmpty()
            if (!response.isSuccessful) {
                throw IOException("HTTP ${response.code}: $responseBody")
            }
            return responseBody
        }
    }
}

object DokiEndpoints {
    const val AUTH_KAKAO = "/api/v1/auth/kakao"
    const val AUTH_GOOGLE = "/api/v1/auth/google"
    const val AUTH_APPLE = "/api/v1/auth/apple"
    const val AUTH_GUEST = "/api/v1/auth/guest"
    const val EXPLORE = "/api/v1/explore"
    const val SHORTS = "/api/v1/shorts"
    const val CONVERSATIONS = "/api/v1/conversations"
    const val CHAT = "/api/chat"
    const val CALL_SESSIONS = "/api/v1/call-sessions"
    const val FOLLOW = "/api/v1/follow"
    const val LIKES = "/api/v1/likes"
    const val MEMBER = "/api/v1/member"
}

private const val CLIENT_PLATFORM_HEADER = "X-Client-Platform"
private const val CLIENT_PLATFORM = "android"
