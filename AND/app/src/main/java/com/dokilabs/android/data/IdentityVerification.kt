package com.dokilabs.android.data

import org.json.JSONObject
import java.net.URI
import java.net.URLDecoder
import java.net.URLEncoder

/**
 * 앱 안 본인인증(KCP)의 주소 규칙. iOS `IdentityVerificationRoute` 와 같다.
 *
 * 서버(`GET /api/v1/identity/app-verify`)가 WebView 용 페이지를 내린다. 페이지는 토큰을 모르고,
 * 할 일이 생기면 약속된 두 주소로 간다 — 앱은 그 탐색을 가로채 자기 토큰으로 서버를 부른다.
 *
 *     /app-verify/consent?identityVerificationId=…   동의 체크 후 "인증" → 동의 기록 → ?start=<id> 로 다시 연다
 *     /app-verify/done?identityVerificationId=…&code=…   KCP 창이 끝남 → POST /identity/verify
 *
 * 순수 규칙이라 android.net.Uri 대신 java.net.URI 로 읽는다(단위 테스트가 JVM 에서 돈다).
 */
object IdentityVerificationRoute {
    const val PAGE_PATH = "/api/v1/identity/app-verify"
    const val CONSENT_PATH = "$PAGE_PATH/consent"
    const val DONE_PATH = "$PAGE_PATH/done"

    /** KCP 제약: 영문·숫자만, 40자 이하. 서버 페이지가 만드는 모양은 `identity` + 32 hex. */
    private val ID_PATTERN = Regex("^[A-Za-z0-9]{8,40}$")

    sealed interface Step {
        /** WebView 가 그대로 연다(서버 페이지·포트원·KCP 화면). */
        data object Load : Step

        /** 동의를 기록한 뒤 [startUrl] 로 인증창을 띄운다. */
        data class Consent(val identityVerificationId: String) : Step

        /** 인증창이 끝났다. [code] 가 있으면 끝나지 않은 것이다(취소·실패·채널 없음). */
        data class Done(val identityVerificationId: String?, val code: String?, val message: String?) : Step

        /** PASS·카드사·통신사 앱(`intent:`·`ispmobile:` 등). WebView 밖으로 넘긴다. */
        data class External(val url: String) : Step
    }

    fun isValidId(id: String?): Boolean = id != null && ID_PATTERN.matches(id)

    fun pageUrl(apiBase: String): String = origin(apiBase) + PAGE_PATH

    fun startUrl(apiBase: String, identityVerificationId: String): String =
        pageUrl(apiBase) + "?start=" + URLEncoder.encode(identityVerificationId, "UTF-8")

    fun classify(url: String, apiBase: String): Step {
        val uri = runCatching { URI(url) }.getOrNull()
        val scheme = uri?.scheme?.lowercase() ?: url.substringBefore(':', "").lowercase()
        if (scheme in WEB_VIEW_SCHEMES) return Step.Load
        if (scheme != "http" && scheme != "https") return Step.External(url)
        if (uri == null || !sameOrigin(uri, apiBase)) return Step.Load
        val query = parseQuery(uri.rawQuery)
        return when (uri.path?.trimEnd('/')) {
            CONSENT_PATH -> {
                val id = query["identityVerificationId"]
                if (isValidId(id)) Step.Consent(id!!) else Step.Done(null, "INVALID_ID", null)
            }
            DONE_PATH -> Step.Done(
                identityVerificationId = query["identityVerificationId"]?.takeIf(::isValidId),
                code = query["code"]?.takeIf { it.isNotBlank() },
                message = query["message"]?.takeIf { it.isNotBlank() },
            )
            else -> Step.Load
        }
    }

    /** WebView 가 스스로 다루는 스킴. 밖으로 넘기면 빈 화면만 남는다. */
    private val WEB_VIEW_SCHEMES = setOf("about", "javascript", "data", "blob", "file")

    private fun origin(apiBase: String): String {
        val uri = URI(apiBase.trim())
        val port = if (uri.port == -1) "" else ":${uri.port}"
        return "${uri.scheme}://${uri.host}$port"
    }

    private fun sameOrigin(uri: URI, apiBase: String): Boolean {
        val base = runCatching { URI(apiBase.trim()) }.getOrNull() ?: return false
        return uri.host.equals(base.host, ignoreCase = true) && effectivePort(uri) == effectivePort(base)
    }

    private fun effectivePort(uri: URI): Int = when {
        uri.port != -1 -> uri.port
        uri.scheme.equals("https", ignoreCase = true) -> 443
        else -> 80
    }

    private fun parseQuery(raw: String?): Map<String, String> =
        raw.orEmpty().split('&').filter { it.isNotEmpty() }.associate { pair ->
            val key = pair.substringBefore('=')
            val value = if ('=' in pair) pair.substringAfter('=') else ""
            decode(key) to decode(value)
        }

    private fun decode(value: String): String = runCatching { URLDecoder.decode(value, "UTF-8") }.getOrDefault(value)
}

/** `POST /identity/verify` 의 결과를 화면이 할 말로 바꾼 것. */
sealed interface IdentityConfirmResult {
    data class Verified(val isAdult: Boolean, val bonusCredits: Int) : IdentityConfirmResult
    data class Failed(val message: String) : IdentityConfirmResult

    companion object {
        /** 클라이언트 오류는 `HTTP 409: {"detail": "…"}` 모양으로 온다(DokiApiClient). */
        fun failureOf(raw: String?): Failed {
            val text = raw.orEmpty()
            val status = Regex("^HTTP (\\d{3})").find(text)?.groupValues?.get(1)?.toIntOrNull()
            val detail = text.substringAfter(": ", "").takeIf { it.startsWith("{") }
                ?.let { runCatching { JSONObject(it).optString("detail") }.getOrNull() }
                ?.takeIf { it.isNotBlank() }
            return Failed(
                when (status) {
                    409 -> LocaleStore.text("이미 다른 계정에서 사용된 인증이에요.", "This verification was already used by another account.")
                    400 -> detail?.takeIf { "완료되지 않았" !in it }
                        ?: LocaleStore.text("본인인증이 완료되지 않았어요. 다시 시도해 주세요.", "Identity verification wasn't completed. Please try again.")
                    401 -> LocaleStore.text("로그인이 풀렸어요. 다시 로그인한 뒤 시도해 주세요.", "You've been signed out. Please sign in and try again.")
                    503 -> LocaleStore.text("지금은 본인인증을 할 수 없어요. 잠시 후 다시 시도해 주세요.", "Identity verification isn't available right now. Please try again later.")
                    else -> LocaleStore.text("본인인증 결과를 확인하지 못했어요. 잠시 후 다시 시도해 주세요.", "Couldn't confirm the verification result. Please try again shortly.")
                },
            )
        }
    }
}
