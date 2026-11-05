package com.dokilabs.android.data

import java.net.URI
import org.json.JSONArray

/*
 * 무료 크레딧 충전소(오퍼월). 광고 네트워크의 미션 페이지를 앱 안 WebView 로 열고(TNK 는 공식 SDK 화면), 미션을 마치면
 * 네트워크가 서버로 콜백해 크레딧이 지급된다 — 앱은 페이지를 열고 돌아왔을 때 잔액을 다시 읽을 뿐이다.
 *
 * 켜고 끄는 것은 서버다. `GET /api/v1/offerwall/providers` 가 빈 목록이면 기능이 꺼진 것이고, MY 에
 * 아무것도 그리지 않는다. 구버전 서버(404)·네트워크 오류·형식 오류도 전부 빈 목록으로 읽는다.
 * 웹 `domain/offerwall.ts` 와 같은 규칙이다. 여기는 순수 함수만 둔다(JVM 단위 테스트로 돈다).
 */

data class OfferwallProvider(
    val provider: String,
    /** 서버가 정한 표시 이름. 번역하지 않는다. */
    val title: String,
    /** 회원 키가 이미 들어 있는 주소. 그대로 연다. */
    val url: String,
)

object Offerwall {
    /** 서버 provider 키. 이 충전소는 WebView 가 아니라 TNK 공식 SDK(오퍼월 화면)로 연다. */
    const val TNK = "tnk"

    /** TNK SDK 로 여는 충전소인가. 나머지는 지금처럼 WebView 다. */
    fun opensWithTnkSdk(provider: OfferwallProvider): Boolean = provider.provider.equals(TNK, ignoreCase = true)

    /**
     * TNK `setUserName` 에 넣는 값. 서버는 콜백의 `md_user_nm` 을 회원 번호로 읽어 크레딧을 준다.
     * 회원을 모르면(비로그인·조회 실패) null — 이 값 없이 열면 미션을 해도 누구에게 줄지 모른다.
     */
    fun tnkUserName(memberId: Int?): String? = memberId?.takeIf { it > 0 }?.toString()

    /**
     * WebView 로 여는 값이라 http(s) 만 받는다. `javascript:`·`intent:` 같은 주소가 섞여 오면 그 항목을
     * 버린다. 개발 서버(http)도 열 수 있게 http 는 허용한다. 호스트가 없으면 버린다.
     */
    fun safeUrl(value: String?): String? {
        val trimmed = value?.trim().orEmpty()
        if (trimmed.isEmpty()) return null
        val uri = runCatching { URI(trimmed) }.getOrNull() ?: return null
        val scheme = uri.scheme?.lowercase() ?: return null
        if (scheme != "https" && scheme != "http") return null
        if (uri.host.isNullOrBlank()) return null
        return trimmed
    }

    /** 응답을 검증해 열 수 있는 항목만 남긴다. 배열이 아니면 빈 목록(= 꺼짐)이다. 같은 provider 는 처음 것만. */
    fun parseProviders(body: String?): List<OfferwallProvider> {
        val list = body?.let { runCatching { JSONArray(it) }.getOrNull() } ?: return emptyList()
        val seen = mutableSetOf<String>()
        return (0 until list.length()).mapNotNull { index ->
            val row = list.optJSONObject(index) ?: return@mapNotNull null
            val provider = row.stringOrNull("provider")?.trim().orEmpty()
            val url = safeUrl(row.stringOrNull("url"))
            if (provider.isEmpty() || url == null || !seen.add(provider)) return@mapNotNull null
            val title = row.stringOrNull("title")?.trim()?.takeIf { it.isNotEmpty() } ?: provider
            OfferwallProvider(provider, title, url)
        }
    }

    /** 돌아왔을 때 잔액이 늘었으면 그만큼을 알린다. 모르거나 줄었으면 0. */
    fun earnedCredits(before: Int?, after: Int?): Int {
        if (before == null || after == null) return 0
        return if (after > before) after - before else 0
    }

    /** 문자열 값만 읽는다. 숫자·null 은 없는 것으로 본다(org.json 의 optString 은 "null" 을 돌려준다). */
    private fun org.json.JSONObject.stringOrNull(key: String): String? =
        if (has(key) && !isNull(key)) (opt(key) as? String) else null
}
