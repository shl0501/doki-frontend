package com.dokilabs.android.data

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import org.json.JSONObject

/*
 * 본인인증으로 여는 잠금(캐릭터·숏츠·게시글).
 *
 * 서버(`android.adult_content_enabled`)가 켜지면 본인인증 전 회원에게 잠긴 캐릭터 카드·숏츠·게시글을
 * 내려 준다 — 원본 주소 없이 얼굴 축소본·흐린 사본만. 화면은 자물쇠 하나만 달고, 누르면 안내 시트를
 * 띄운 뒤 앱 안 본인인증(KCP)으로 보낸다. 나이 숫자나 등급 문구는 어디에도 쓰지 않는다(대표 지시).
 *
 * 판정은 순수 함수로 두어 JVM 단위 테스트에서 그대로 돈다.
 */

/** 무엇이 잠겼나 — 시트 문구만 다르다(캐릭터는 "만날 수", 콘텐츠는 "볼 수"). */
enum class LockSubject { Character, Content }

/** 잠금 안내 시트 한 번. [reason] 은 서버 `lock_reason` 값이다. */
data class ContentLockPrompt(
    val subject: LockSubject,
    val reason: String,
    val characterId: String? = null,
)

/** 시트가 무엇을 보여 줄지. */
enum class LockSheetMode {
    /** 본인인증하기 버튼을 띄운다. */
    Verify,
    /** 게스트 — 로그인한 뒤 인증할 수 있다고 알린다. */
    SignInFirst,
    /** 본인인증 진입점(`android.identity_verification`)이 아직 꺼져 있다. 버튼 없이 안내만. */
    NotYetAvailable,
    /** 인증으로 풀리지 않는다(인증 결과 미성년·지역 제한). 버튼 없이 안내만. */
    NotAllowed,
}

object ContentLock {
    const val IDENTITY = "identity_verification_required"
    const val ADULT_REQUIRED = "adult_required"
    const val SELF_DECLARATION = "self_declaration_required"
    const val REGION = "region_restricted"

    /** 서버 `lock_reason` 을 다듬는다. 비었거나 "null" 이면 null. */
    fun normalize(raw: String?): String? =
        raw?.trim()?.lowercase()?.takeIf { it.isNotEmpty() && it != "null" }

    /** 서버 403 코드 → `lock_reason`. 본인인증 축 코드가 아니면 null. */
    fun reasonFromCode(code: String?): String? = when (code?.trim()?.uppercase()) {
        "IDENTITY_VERIFICATION_REQUIRED" -> IDENTITY
        "ADULT_REQUIRED" -> ADULT_REQUIRED
        "ADULT_SELF_DECLARATION_REQUIRED" -> SELF_DECLARATION
        "REGION_RESTRICTED" -> REGION
        else -> null
    }

    /**
     * 실패 메시지(`HTTP 403: {"detail": {"code": "..."}}`)에서 잠금 사유를 읽는다. 아니면 null.
     * [com.dokilabs.android.network.DokiApiClient] 가 실패를 그 모양으로 던진다.
     */
    fun reasonFromFailure(message: String?): String? {
        val text = message?.trim() ?: return null
        val match = Regex("""^HTTP (\d+):\s*(.*)$""", RegexOption.DOT_MATCHES_ALL).find(text) ?: return null
        if (match.groupValues[1] != "403") return null
        val detail = runCatching { JSONObject(match.groupValues[2]).optJSONObject("detail") }.getOrNull() ?: return null
        return reasonFromCode(detail.optString("code"))
    }

    /** 이 사유·스위치·회원 상태에서 시트가 무엇을 보여 줄지. */
    fun sheetMode(reason: String?, identityEnabled: Boolean, isMember: Boolean): LockSheetMode = when (normalize(reason)) {
        ADULT_REQUIRED, REGION -> LockSheetMode.NotAllowed
        // 해외 "18세 이상" 확인은 KCP 스위치와 무관하다.
        SELF_DECLARATION -> if (isMember) LockSheetMode.Verify else LockSheetMode.SignInFirst
        else -> when {
            !identityEnabled -> LockSheetMode.NotYetAvailable
            !isMember -> LockSheetMode.SignInFirst
            else -> LockSheetMode.Verify
        }
    }

    /**
     * 인증 전 목록([before])에서 잠겨 있다가 새 목록([after])에서 열린 캐릭터 id. [after] 의 순서를 따른다.
     */
    fun newlyUnlocked(before: List<DokiCharacter>, after: List<DokiCharacter>): List<String> {
        val wasLocked = before.filter { it.locked }.map { it.id }.toSet()
        return after.filter { !it.locked && it.id in wasLocked }.map { it.id }
    }

    /** 새로 열린 캐릭터([fresh])를 맨 앞에 세운다. 나머지 순서는 그대로다. */
    fun frontNew(characters: List<DokiCharacter>, fresh: Set<String>): List<DokiCharacter> {
        if (fresh.isEmpty()) return characters
        val (front, rest) = characters.partition { it.id in fresh }
        return front + rest
    }

    // ---- 화면 상태 ----

    /** 지금 띄울 시트. 화면 맨 위(MainActivity)가 읽어 그린다. */
    var pending: ContentLockPrompt? by mutableStateOf(null)
        private set

    fun prompt(prompt: ContentLockPrompt) {
        pending = prompt
    }

    fun dismiss() {
        pending = null
    }

    /** 403 실패를 보고 잠금 사유면 시트를 띄운다. 띄웠으면 true. */
    fun promptFromFailure(message: String?, subject: LockSubject, characterId: String? = null): Boolean {
        val reason = reasonFromFailure(message) ?: return false
        prompt(ContentLockPrompt(subject, reason, characterId))
        return true
    }

    // ---- NEW 표시(인증 뒤 새로 열린 캐릭터, 처음 열어 볼 때까지) ----

    private const val PREFS = "dokilabs.content_lock"
    private const val KEY_NEW = "new_character_ids"
    private var preferences: android.content.SharedPreferences? = null

    /** 새로 열려 아직 열어 보지 않은 캐릭터 id. */
    var newCharacterIds: Set<String> by mutableStateOf(emptySet())
        private set

    fun init(context: Context) {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        preferences = prefs
        newCharacterIds = prefs.getStringSet(KEY_NEW, emptySet()).orEmpty().toSet()
    }

    fun markNew(ids: Collection<String>) {
        if (ids.isEmpty()) return
        save(newCharacterIds + ids)
    }

    /** 처음 열어 봤다 — NEW 를 뗀다. */
    fun markSeen(id: String) {
        if (id in newCharacterIds) save(newCharacterIds - id)
    }

    private fun save(ids: Set<String>) {
        newCharacterIds = ids
        preferences?.edit()?.putStringSet(KEY_NEW, ids)?.apply()
    }
}
