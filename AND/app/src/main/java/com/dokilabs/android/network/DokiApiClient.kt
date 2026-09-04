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
        .callTimeout(Duration.ofSeconds(20))
        .connectTimeout(Duration.ofSeconds(10))
        .build()

    fun get(path: String, query: Map<String, String?> = emptyMap()): String =
        execute("GET", path, query = query)

    fun post(path: String, body: String = "{}"): String =
        execute("POST", path, body)

    fun patch(path: String, body: String): String = execute("PATCH", path, body)

    fun delete(path: String): String = execute("DELETE", path)

    private fun execute(
        method: String,
        path: String,
        body: String? = null,
        query: Map<String, String?> = emptyMap(),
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
        if (url.host == "10.0.2.2") {
            builder.header("Host", "127.0.0.1:${url.port}")
        }
        tokenProvider()?.takeIf { it.isNotBlank() }?.let {
            builder.header("Authorization", "Bearer $it")
        }

        val request = when (method) {
            "GET" -> builder.get().build()
            "POST" -> builder.post((body ?: "{}").toRequestBody(json)).build()
            "PATCH" -> builder.patch((body ?: "{}").toRequestBody(json)).build()
            "DELETE" -> builder.delete().build()
            else -> error("Unsupported method $method")
        }

        client.newCall(request).execute().use { response ->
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
