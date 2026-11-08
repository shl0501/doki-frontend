package com.dokilabs.android.network

import com.dokilabs.android.data.LocaleStore
import android.util.Log
import com.dokilabs.android.data.CallActionItem
import com.dokilabs.android.data.CallActionList
import com.dokilabs.android.data.CallActionCategory
import com.dokilabs.android.data.PaidFields
import com.dokilabs.android.data.PaidOffer
import com.dokilabs.android.data.StageLabels
import com.dokilabs.android.data.purchaseRequestBody
import com.dokilabs.android.data.StorePolicy
import com.dokilabs.android.data.ContentLock
import com.dokilabs.android.data.LockSubject
import com.dokilabs.android.data.CallOutcome
import com.dokilabs.android.data.ChatMessage
import com.dokilabs.android.data.CallStage
import com.dokilabs.android.data.CreditHistoryItem
import com.dokilabs.android.data.ChatPhotoUnlockRequest
import com.dokilabs.android.data.chatPhotoOf
import com.dokilabs.android.data.MessageKind
import com.dokilabs.android.data.ChatRow
import com.dokilabs.android.data.BlockedCharacter
import com.dokilabs.android.data.DokiCharacter
import com.dokilabs.android.data.DokiPost
import com.dokilabs.android.data.PostMedia
import com.dokilabs.android.data.LikedGalleryMedia
import com.dokilabs.android.data.LikedShort
import com.dokilabs.android.data.IdentityConfirmResult
import com.dokilabs.android.data.IdentityStatus
import com.dokilabs.android.data.MemberProfile
import com.dokilabs.android.data.contentLocaleFor
import com.dokilabs.android.data.acceptsTermsLocale
import com.dokilabs.android.data.NoticeItem
import com.dokilabs.android.data.ShortItem
import com.dokilabs.android.data.TermsDocument
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.withContext
import kotlinx.coroutines.ensureActive
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject
import java.util.concurrent.atomic.AtomicLong
import java.util.UUID
import java.net.URLEncoder

data class DokiHomeData(
    val apiConnected: Boolean,
    val errorMessage: String?,
    val characters: List<DokiCharacter>,
    val posts: List<DokiPost>,
    val shorts: List<ShortItem>,
    val chatRows: List<ChatRow>,
    val following: List<DokiCharacter> = emptyList(),
    val likedShorts: List<LikedShort> = emptyList(),
    val likedGallery: List<LikedGalleryMedia> = emptyList(),
    /**
     * 서버가 게스트라서 숏츠 목록을 잘라 준 것(`guest_limited`).
     *
     * 30편을 달라고 해도 3편만 온다 — 앱이 잘못 부르는 게 아니라 게스트 한도다
     * (iOS `GuestShortsGate` / 웹 `GUEST_SHORTS_LIMIT`). 이 값을 안 보면 격자가
     * 세 칸만 그려지고 아래가 빈 채로 남아서, 고장 난 화면처럼 보인다.
     */
    val shortsGuestLimited: Boolean = false,
    val exploreLoadFailed: Boolean = false,
)

data class DokiProfileData(
    val character: DokiCharacter,
    val posts: List<DokiPost>,
    val shorts: List<ShortItem>,
)

data class RoomPreferences(val isPinned: Boolean, val notificationsMuted: Boolean)

/** chat-svc가 한 턴을 평가한 뒤 보내는 현재 스테이지 공략도 절대값. */
data class AffinityUpdate(
    val score: Int,
    val target: Int,
    val turnNo: Int,
    val turnTotal: Int?,
    val topCategory: String?,
)


data class FollowupClipPick(
    val url: String,
    val kind: String,
    /** 고른 클립의 무드. 클립이 끝나면 대기 영상을 이 무드로 잇는다(iOS `followupMood`). */
    val mood: String? = null,
)

/**
 * 한 단계의 통화 클립 세트(iOS `CallClips`). `stage` 는 서버가 실제로 준 단계다 —
 * 그 단계 세트가 없으면 아래 단계로 내려 준다(ADR-0015).
 */
data class CallClipSet(
    val stage: Int?,
    /** 무드(good/bad …)별 대기 영상. */
    val idle: Map<String, List<String>>,
    val speaking: List<String>,
    /** (clip_key, url) */
    val reaction: List<Pair<String, String>>,
    val followup: List<Pair<String, String>>,
) {
    /** 그 무드의 대기 영상. 없으면 아무 무드나(iOS `idleURLs(mood:)`). */
    fun idleUrls(mood: String): List<String> =
        idle[mood].orEmpty().ifEmpty { idle.values.flatten() }

    /** 통화가 붙고 처음 틀 만한 인사 클립. 어느 게 뽑힐지 모르니 인사 자리 후보를 앞에 세운다. */
    val greetingUrls: List<String>
        get() = reaction.filter { (key, _) -> listOf("greet", "wave", "bow").any { key.contains(it) } }
            .map { it.second }
}

data class ReplySuggestionItem(
    val id: String,
    val text: String,
)

object DokiSession {
    @Volatile
    var accessToken: String? = null
        private set

    /**
     * 지금 토큰이 회원 것인가(게스트가 아닌가).
     *
     * 유효한 회원 토큰은 Keystore 암호화 저장소에서 복원한다. 게스트 토큰은 보존하지 않는다.
     */
    @Volatile var isMember: Boolean = false
        private set

    val changes = kotlinx.coroutines.flow.MutableStateFlow(0L)
    var restored = false

    fun restore(token: String) { update(token, member = true); restored = true }

    @Synchronized fun installGuestIfEmpty(token: String) {
        // 로그인 전에 시작된 게스트 요청이 늦게 끝나도 회원 세션을 덮지 않는다.
        if (accessToken == null) update(token)
    }

    @Synchronized fun update(token: String?, member: Boolean = false) {
        val previousMemberToken = accessToken.takeIf { isMember }
        // 주인이 바뀌면 관계 단계 캐시를 비운다. 안 그러면 새 계정이 앞 사람의 여자친구를 물려받는다.
        if (token?.takeIf { it.isNotBlank() } != accessToken) com.dokilabs.android.data.RelationshipStages.clear()
        accessToken = token?.takeIf { it.isNotBlank() }
        isMember = accessToken != null && member
        restored = false
        com.dokilabs.android.auth.MemberSessionPersistence.save(accessToken.takeIf { isMember })
        changes.value += 1
        com.dokilabs.android.push.PushRegistration.sessionChanged(previousMemberToken, accessToken.takeIf { isMember })
    }
}

class DokiRepository(
    private val client: DokiApiClient = DokiApiClient(tokenProvider = { DokiSession.accessToken }),
) {
    /** 화면 수명과 무관하게 끝까지 보내야 하는 요청(나가기 알림). */
    private val backgroundScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    private fun localizedTermsPath(): String {
        val locale = URLEncoder.encode(selectedUILocale(), Charsets.UTF_8.name())
        return "/api/v1/terms?locale=$locale&jurisdiction=GLOBAL"
    }

    /**
     * 서버에 보내는 앱 언어. 화면 글자와 같은 값([com.dokilabs.android.data.LocaleStore.current])이다 —
     * 예전에는 Locale.getDefault() 를 읽어서, 설정 변경 뒤 화면은 영어인데 캐릭터는 폰 언어로 받아 왔다.
     */
    private fun selectedUILocale(): String = LocaleStore.current()
    suspend fun loadHome(): DokiHomeData = withContext(Dispatchers.IO) {
        var connected = false
        var error: String? = null

        try {
            ensureGuestSession()
            connected = true
        } catch (t: Throwable) {
            error = LocaleStore.text("게스트 로그인 실패: {msg}", "Guest login failed: {msg}").replace("{msg}", t.message.orEmpty())
            Log.w(TAG, error, t)
        }

        val exploreResult = runApi("explore", ::fetchExplore).also {
            connected = connected || it != null
        }
        val characters = exploreResult.orEmpty()

        val posts = characters.mapIndexed { index, character ->
            DokiPost(
                id = character.id.toIntOrNull() ?: index,
                characterId = character.id,
                characterName = character.name,
                time = LocaleStore.text("방금", "Just now"),
                text = character.description,
                likes = 0,
                imageUrl = character.imageUrl,
                fullUrl = character.imageUrl,
            )
        }

        val shorts = runApi("shorts") { fetchShorts(characters) }.also {
            connected = connected || it != null
        }.orEmpty()

        val chatRows = runApi("conversations") { fetchConversations(characters) }.also {
            connected = connected || it != null
        }.orEmpty()
        val following = runApi("following", ::fetchFollowing).also {
            connected = connected || it != null
        }.orEmpty()
        val likedShorts = runApi("liked shorts", ::fetchLikedShorts).orEmpty()
        val likedGallery = runApi("liked gallery", ::fetchLikedGallery).orEmpty()

        DokiHomeData(
            apiConnected = connected,
            errorMessage = error,
            characters = characters,
            posts = posts,
            shorts = shorts,
            chatRows = chatRows,
            following = following,
            likedShorts = likedShorts,
            likedGallery = likedGallery,
            shortsGuestLimited = shortsGuestLimited,
            exploreLoadFailed = exploreResult == null,
        )
    }

    suspend fun setFollowed(characterId: String, followed: Boolean): Boolean = withContext(Dispatchers.IO) {
        ensureGuestSession()
        runCatching {
            if (followed) {
                client.post("/api/v1/characters/$characterId/follow")
            } else {
                client.delete("/api/v1/characters/$characterId/follow")
            }
            true
        }.getOrElse {
            Log.w(TAG, "follow failed: ${it.message}", it)
            false
        }
    }

    suspend fun recordExploreSwipe(characterId: String, action: String) = withContext(Dispatchers.IO) {
        if (DokiSession.accessToken.isNullOrBlank()) return@withContext
        runCatching {
            client.post(
                "/api/v1/explore/$characterId/swipe",
                JSONObject().put("action", action).toString(),
            )
        }.onFailure {
            Log.w(TAG, "explore swipe failed: ${it.message}", it)
        }
    }

    suspend fun refreshMemberData(previous: DokiHomeData): DokiHomeData = withContext(Dispatchers.IO) {
        val following = runApi("following", ::fetchFollowing) ?: previous.following
        val liked = runApi("liked shorts", ::fetchLikedShorts) ?: previous.likedShorts
        val calls = runApi("conversations") { fetchConversations(previous.characters) } ?: previous.chatRows
        val followingIds = following.map { it.id }.toSet()
        val likedIds = liked.map { it.id }.toSet()
        previous.copy(
            characters = previous.characters.map { it.copy(isFollowing = it.id in followingIds) },
            following = following,
            chatRows = calls,
            likedShorts = liked,
            likedGallery = runApi("liked gallery", ::fetchLikedGallery) ?: previous.likedGallery,
            shorts = previous.shorts.map { it.copy(liked = it.id in likedIds) },
        )
    }

    suspend fun setGalleryLiked(id: Int, liked: Boolean): Boolean = withContext(Dispatchers.IO) {
        runCatching {
            ensureGuestSession()
            if (liked) client.post("/api/v1/gallery/$id/like") else client.delete("/api/v1/gallery/$id/like")
            true
        }.getOrDefault(false)
    }

    /** Likes responses contain thumbnails only. Resolve playable media without touching feed cursors. */
    suspend fun resolveLikedShort(item: LikedShort): ShortItem? = withContext(Dispatchers.IO) {
        var cursor: String? = null
        val visited = mutableSetOf<String>()
        do {
            val page = JSONObject(client.get(DokiEndpoints.SHORTS,
                mapOf("limit" to "50", "character_id" to item.characterId, "cursor" to cursor, "locale" to contentLocaleFor(selectedUILocale()))))
            val rows = page.optJSONArray("shorts").orEmpty()
            for (i in 0 until rows.length()) {
                val row = rows.optJSONObject(i) ?: continue
                if (row.optInt("id") == item.id) return@withContext row.toShortItem(i, row.toCharacter(i))
                    .copy(caption = item.caption, sound = "", comments = 0, liked = true)
                    .takeIf { StorePolicy.allows(it) }
            }
            cursor = page.optStringOrNull("next_cursor")
        } while (cursor != null && visited.add(cursor))
        null
    }

    /**
     * 숏츠 한 편을 다시 받는다. 산 뒤 원본 주소를 얻는 데 쓴다 — 잠긴 편은 목록에 재생 주소가 없다.
     * 그 캐릭터의 목록을 넘기며 같은 id 를 찾는다. 없으면 null.
     */
    suspend fun refetchShort(item: ShortItem): ShortItem? = withContext(Dispatchers.IO) {
        runApi("short refetch") {
            var cursor: String? = null
            val visited = mutableSetOf<String>()
            do {
                val page = JSONObject(client.get(DokiEndpoints.SHORTS,
                    mapOf("limit" to "50", "character_id" to item.character.id, "cursor" to cursor, "locale" to contentLocaleFor(selectedUILocale()))))
                val rows = page.optJSONArray("shorts").orEmpty()
                for (i in 0 until rows.length()) {
                    val row = rows.optJSONObject(i) ?: continue
                    if (row.optInt("id") == item.id) return@runApi row.toShortItem(i, item.character)
                }
                cursor = page.optStringOrNull("next_cursor")
            } while (cursor != null && visited.add(cursor))
            null
        }
    }

    /**
     * 유료 콘텐츠 상품 하나를 크레딧으로 산다(`POST /api/v1/products/{id}/purchase`).
     *
     * [idempotencyKey] 는 구매 시트를 열 때마다 새로 만든다 — 같은 시트에서 다시 눌러도 한 번만
     * 산다. 실패는 `IOException("HTTP 402: …")` 그대로 던진다. 화면이
     * [com.dokilabs.android.data.purchaseFailureOf] 로 읽는다. 성공하면 남은 잔액(모르면 null).
     */
    suspend fun purchaseProduct(offer: PaidOffer, idempotencyKey: String): Int? = withContext(Dispatchers.IO) {
        ensureGuestSession()
        val response = client.post(
            "/api/v1/products/${offer.productId}/purchase",
            purchaseRequestBody(offer),
            headers = mapOf("Idempotency-Key" to idempotencyKey),
        )
        runCatching { JSONObject(response) }.getOrNull()
            ?.let { if (it.has("balance") && !it.isNull("balance")) it.optInt("balance") else null }
    }

    suspend fun setShortLiked(shortId: Int, liked: Boolean): Boolean = withContext(Dispatchers.IO) {
        ensureGuestSession()
        runCatching {
            if (liked) {
                client.post("/api/v1/shorts/$shortId/like")
            } else {
                client.delete("/api/v1/shorts/$shortId/like")
            }
            true
        }.getOrElse {
            Log.w(TAG, "short like failed: ${it.message}", it)
            false
        }
    }

    /**
     * 펼쳐 본 쇼츠를 서버에 남긴다(`POST /shorts/{id}/view`). 서버가 피드를 "안 본 편 먼저"로 줄 세울 때 쓴다.
     * 실패는 조용히 넘긴다 — 순서가 조금 덜 맞을 뿐 재생에는 상관없다.
     */
    suspend fun recordShortsView(shortId: Int) = withContext(Dispatchers.IO) {
        runCatching {
            ensureGuestSession()
            client.post("/api/v1/shorts/$shortId/view")
        }.onFailure { Log.w(TAG, "short view record failed: ${it.message}") }
        Unit
    }

    suspend fun loadProfile(character: DokiCharacter): DokiProfileData = withContext(Dispatchers.IO) {
        ensureGuestSession()
        val detailed = runApi("character profile") { fetchCharacterProfile(character.id) }
            ?.let { mergeCharacter(character, it) }
            ?: character
        val posts = runApi("character gallery") { fetchGallery(character.id, detailed.name) }.orEmpty()
        val shorts = runApi("character shorts") { fetchShorts(listOf(detailed), character.id, 50) }.orEmpty()
            .filter { it.character.id == character.id }
        DokiProfileData(detailed, posts, shorts)
    }

    suspend fun fetchMessages(characterId: String): List<ChatMessage> = withContext(Dispatchers.IO) {
        ensureGuestSession()
        val body = client.get(
            "/api/v1/conversations/$characterId/messages",
            mapOf("limit" to "30"),
        )
        val messages = JSONObject(body).getJSONArray("messages")
        // 예전에는 응답을 무조건 뒤집었다(iOS 도 같은 실수를 했다). 서버는 오래된 순으로
        // 주므로 뒤집으면 대화방이 거꾸로 그려진다. 순서는 응답이 아니라 시각으로 정한다 —
        // created_at 은 UTC ISO-8601 이라 문자열 비교로도 시간 순서가 맞는다.
        val rows = (0 until messages.length()).mapNotNull { index ->
            val row = messages.optJSONObject(index) ?: return@mapNotNull null
            // 사진 행은 content 가 제목뿐이라, 텍스트 말풍선이 아니라 사진으로 그린다 (iOS 와 같다).
            val photoRow = row.optJSONObject("photo")
            if (photoRow != null) {
                return@mapNotNull ChatMessage(
                    id = row.optInt("id", index),
                    fromMe = false,
                    text = photoRow.optStringOrNull("title").orEmpty(),
                    kind = MessageKind.Photo,
                    createdAt = row.optString("created_at").ifBlank { null },
                    photo = chatPhotoOf(photoRow),
                )
            }
            ChatMessage(
                id = row.optInt("id", index),
                fromMe = row.optString("role") in setOf("member", "user"),
                text = row.optStringOrNull("content")?.trim()?.takeIf { it.isNotEmpty() }
                    ?: return@mapNotNull null,
                createdAt = row.optString("created_at").ifBlank { null },
            )
        }.filter { StorePolicy.allows(it) }
        // 시각이 하나라도 비어 오면(구버전 응답) 받은 순서를 그대로 둔다.
        if (rows.any { it.createdAt == null }) rows
        else rows.sortedWith(compareBy({ it.createdAt }, { it.id }))
    }

    /**
     * 본인인증 상태. 인증 자체는 앱 안 WebView([com.dokilabs.android.IdentityVerificationActivity])가
     * 띄우는 KCP 창에서 하고, 끝나면 [confirmIdentityVerification] 이 서버에 확정한다.
     */
    /**
     * 해외 "18세 이상입니다" 자기 신고(`POST /members/me/adult-self-declaration`). 성공하면 바뀐
     * `adult_gate`(null 이면 열림), 실패는 서버 메시지("HTTP 409: {...}")를 담은 실패.
     */
    suspend fun selfDeclareAdult(): Result<String?> = withContext(Dispatchers.IO) {
        runCatching {
            val row = JSONObject(client.post("/api/v1/members/me/adult-self-declaration", JSONObject().put("is_adult", true).toString()))
            if (row.isNull("adult_gate")) null else row.optString("adult_gate")
        }
    }

    suspend fun loadIdentityStatus(): IdentityStatus? = withContext(Dispatchers.IO) {
        ensureGuestSession()
        runApi("identity status") {
            val row = JSONObject(client.get("/api/v1/identity/me"))
            IdentityStatus(
                verified = row.optBoolean("verified"),
                isAdult = row.optBoolean("is_adult"),
                adultGate = if (row.isNull("adult_gate")) null else row.optString("adult_gate", "identity"),
            )
        }
    }

    /**
     * 본인인증 개인정보 수집·이용 동의를 남긴다(`POST /members/me/consent/actions`).
     * 인증창을 띄우기 **전에** 그 인증 건 id 에 묶어 둔다. 동의는 인증이 아니다.
     */
    suspend fun recordIdentityConsent(identityVerificationId: String): Boolean = withContext(Dispatchers.IO) {
        if (!DokiSession.isMember) return@withContext false
        runApi("identity consent") {
            client.post(
                "/api/v1/members/me/consent/actions",
                JSONObject()
                    .put("action", "identity_verification")
                    .put("request_id", identityVerificationId)
                    .put("source", "android")
                    // 동의 화면(서버 페이지)은 국내 KCP 문서 하나만 보여 준다.
                    .put("locale", "ko-KR")
                    .put("jurisdiction", "KR")
                    .toString(),
            )
            true
        } ?: false
    }

    /**
     * KCP 창이 끝난 뒤 인증 건을 서버에 확정한다(`POST /identity/verify`). 서버가 포트원에 직접
     * 물어 성인 여부를 정한다 — 앱이 보내는 것은 id 하나뿐이다.
     */
    suspend fun confirmIdentityVerification(identityVerificationId: String): IdentityConfirmResult =
        withContext(Dispatchers.IO) {
            try {
                val row = JSONObject(
                    client.post(
                        "/api/v1/identity/verify",
                        JSONObject().put("identity_verification_id", identityVerificationId).toString(),
                        timeoutSeconds = 30,
                    ),
                )
                IdentityConfirmResult.Verified(
                    isAdult = row.optBoolean("is_adult"),
                    bonusCredits = row.optInt("preregister_bonus_credits", 0),
                )
            } catch (error: kotlinx.coroutines.CancellationException) {
                throw error
            } catch (error: Exception) {
                Log.w(TAG, "identity verify failed: ${error.message}", error)
                IdentityConfirmResult.failureOf(error.message)
            }
        }

    /**
     * 무료 크레딧 충전소 목록(`GET /offerwall/providers`). 빈 목록이면 기능이 꺼진 것이다.
     *
     * **던지지 않는다.** 이 엔드포인트가 없는 구버전 서버(404)·네트워크 오류·형식 오류·게스트는 모두
     * 빈 목록이다 — 기존 사용자에게는 아무것도 달라지지 않아야 한다. http(s) 주소만 남긴다.
     */
    suspend fun loadOfferwallProviders(): List<com.dokilabs.android.data.OfferwallProvider> = withContext(Dispatchers.IO) {
        if (!DokiSession.isMember) return@withContext emptyList()
        runApi("offerwall providers") {
            com.dokilabs.android.data.Offerwall.parseProviders(client.get("/api/v1/offerwall/providers"))
        }.orEmpty()
    }

    /**
     * 출석 상태(`GET /members/me/attendance`). 게스트·실패·모양이 틀리면 null — MY 탭은 카드를 숨긴다.
     */
    suspend fun loadAttendance(): com.dokilabs.android.data.AttendanceStatus? = withContext(Dispatchers.IO) {
        if (!DokiSession.isMember) return@withContext null
        runApi("attendance") {
            com.dokilabs.android.data.AttendanceStatus.parse(client.get("/api/v1/members/me/attendance"))
        }
    }

    /**
     * 오늘 출석하고 보상을 받는다(`POST /members/me/attendance`). 같은 날 두 번째는 서버가 already=true 로
     * 0 을 준다. 꺼짐(403 ATTENDANCE_DISABLED)·게스트·망 오류는 null.
     */
    suspend fun claimAttendance(): com.dokilabs.android.data.AttendanceClaim? = withContext(Dispatchers.IO) {
        if (!DokiSession.isMember) return@withContext null
        runApi("attendance claim") {
            com.dokilabs.android.data.AttendanceClaim.parse(
                // 하루 한 번은 서버가 날짜(KST)로 지킨다(idempotency `attendance:{날짜}`). 앱은 키를 따로 싣지 않는다.
                client.post("/api/v1/members/me/attendance", "{}"),
            )
        }
    }

    /**
     * 앱 안 피드백을 물을지(`GET /members/me/feedback`). 게스트·실패는 null — 묻지 않는다.
     */
    suspend fun loadFeedbackStatus(): com.dokilabs.android.data.FeedbackStatus? = withContext(Dispatchers.IO) {
        if (!DokiSession.isMember) return@withContext null
        runApi("feedback") {
            com.dokilabs.android.data.FeedbackStatus.parse(client.get("/api/v1/members/me/feedback"))
        }
    }

    /**
     * 앱 안 피드백을 보내고 처음 한 번 보상을 받는다(`POST /members/me/feedback`). 두 번은 서버가
     * already=true 로 막는다. 꺼짐·게스트·망 오류는 null.
     */
    suspend fun submitFeedback(rating: Int, comment: String): com.dokilabs.android.data.FeedbackClaim? = withContext(Dispatchers.IO) {
        if (!DokiSession.isMember) return@withContext null
        runApi("feedback submit") {
            com.dokilabs.android.data.FeedbackClaim.parse(
                client.post(
                    "/api/v1/members/me/feedback",
                    com.dokilabs.android.data.FeedbackClaim.body(rating, comment, com.dokilabs.android.data.LocaleStore.language()),
                ),
            )
        }
    }

    /** 피드백 창을 그냥 닫았다. 서버가 며칠 뒤 다시·최대 세 번까지만 묻게 센다. 실패는 버린다. */
    suspend fun dismissFeedback(): Unit = withContext(Dispatchers.IO) {
        if (!DokiSession.isMember) return@withContext
        runApi("feedback dismiss") { client.post("/api/v1/members/me/feedback/dismiss", "{}") }
        Unit
    }

    suspend fun loadMemberProfile(): MemberProfile? = withContext(Dispatchers.IO) {
        ensureGuestSession()
        runApi("member profile") {
            val row = JSONObject(client.get("/api/v1/members/me"))
            MemberProfile(
                id = row.optInt("id"),
                email = row.optStringOrNull("email"),
                nickname = row.optStringOrNull("nickname"),
                creditBalance = row.optInt("credit_balance"),
                followingCount = row.optInt("following_count"),
                birthDate = row.optStringOrNull("birth_date"),
                gender = row.optStringOrNull("gender"),
                preferredLocale = row.optStringOrNull("preferred_locale"),
                contentLocale = row.optStringOrNull("content_locale"),
            )
        }
    }

    /** 서버가 기록한 크레딧 충전·사용 내역. 결제 화면과 별개로 읽기 전용으로 제공한다. */
    suspend fun loadCreditHistory(): List<CreditHistoryItem> = withContext(Dispatchers.IO) {
        ensureGuestSession()
        runApi("credit history") {
            val rows = JSONObject(client.get("/api/v1/members/me/payments"))
                .optJSONArray("items").orEmpty()
            (0 until rows.length()).mapNotNull { index ->
                val row = rows.optJSONObject(index) ?: return@mapNotNull null
                CreditHistoryItem(
                    id = row.optInt("id", index),
                    transactionType = row.optStringOrNull("transaction_type"),
                    changeAmount = if (row.has("change_amount") && !row.isNull("change_amount")) row.optInt("change_amount") else null,
                    paidAmount = if (row.has("paid_amount") && !row.isNull("paid_amount")) row.optInt("paid_amount") else null,
                    freeAmount = if (row.has("free_amount") && !row.isNull("free_amount")) row.optInt("free_amount") else null,
                    createdAt = row.optString("created_at"),
                    expiresAt = row.optStringOrNull("expires_at"),
                )
            }
        }.orEmpty()
    }

    suspend fun updateMemberProfile(
        nickname: String,
        birthDate: String,
        gender: String,
    ): MemberProfile = withContext(Dispatchers.IO) {
        ensureGuestSession()
        val row = JSONObject(
            client.patch(
                "/api/v1/members/me",
                JSONObject()
                    .put("nickname", nickname)
                    .put("birth_date", birthDate)
                    .put("gender", gender)
                    .toString(),
            ),
        )
        MemberProfile(
            id = row.optInt("id"),
            email = row.optStringOrNull("email"),
            nickname = row.optStringOrNull("nickname"),
            creditBalance = row.optInt("credit_balance"),
            followingCount = row.optInt("following_count"),
            birthDate = row.optStringOrNull("birth_date"),
            gender = row.optStringOrNull("gender"),
            preferredLocale = row.optStringOrNull("preferred_locale"),
            contentLocale = row.optStringOrNull("content_locale"),
        )
    }

    private class PreferenceContext(val token: String?, val generation: Long, @Volatile var intent: Long) {
        val mutex = Mutex()
        @Volatile var selectedLocale: String? = null
        @Volatile var dirty = false
    }
    private val preferenceSequence = AtomicLong(0)
    private var preferenceOwner: PreferenceContext? = null
    @Volatile private var guestLocalePatchUnsupported = false

    @Synchronized private fun preferenceContext(): PreferenceContext {
        val token = DokiSession.accessToken
        val generation = DokiSession.changes.value
        return preferenceOwner?.takeIf { it.token == token && it.generation == generation }
            ?: PreferenceContext(token, generation, preferenceSequence.incrementAndGet()).also { preferenceOwner = it }
    }
    private fun ownsPreferences(owner: PreferenceContext, version: Long = owner.intent): Boolean =
        owner.token == DokiSession.accessToken && owner.generation == DokiSession.changes.value && owner.intent == version

    /** 클릭 시점에 선택과 소유 계정을 함께 기록한다. */
    @Synchronized fun recordLocaleSelection(locale: String): Long {
        val owner = preferenceContext()
        owner.selectedLocale = locale
        owner.dirty = true
        owner.intent = preferenceSequence.incrementAndGet()
        return owner.intent
    }
    fun preferenceIntentVersion(): Long = preferenceContext().intent
    fun isPreferenceIntentCurrent(version: Long, token: String?): Boolean =
        preferenceContext().let { it.intent == version && it.token == token && ownsPreferences(it) }

    private fun patchLocale(owner: PreferenceContext, version: Long, field: String, value: String) {
        check(ownsPreferences(owner, version)) { "locale preference owner changed" }
        client.patch("/api/v1/members/me/preferences", JSONObject().put(field, value).toString(), accessToken = owner.token)
    }

    suspend fun updatePreferredLocale(
        locale: String, isGuest: Boolean = false, intentVersion: Long = recordLocaleSelection(locale),
    ): Boolean = withContext(Dispatchers.IO) {
        val owner = preferenceContext()
        owner.mutex.withLock {
            if (!ownsPreferences(owner, intentVersion)) return@withLock false
            runCatching {
                val content = requireNotNull(contentLocaleFor(locale))
                patchLocale(owner, intentVersion, "content_locale", content)
                if (!isGuest && ownsPreferences(owner, intentVersion)) patchLocale(owner, intentVersion, "preferred_locale", locale)
                if (ownsPreferences(owner, intentVersion)) owner.dirty = false
                true
            }.getOrDefault(false)
        }
    }

    /**
     * [localChoice] 는 이 폰에서 고른 화면 언어다. 있으면 계정에 저장된 언어보다 앞선다 — 화면은 힌디어인데
     * 계정에 예전 한국어가 남아 통화·대화만 한국어로 나오던 일(언어 저장이 실패했을 때)을 막는다. 계정 값이
     * 다르면 이 값으로 고쳐 둔다. 없으면(새 폰·재설치) 계정 언어를 따른다.
     */
    suspend fun restorePreferredLocale(currentLocale: String, isGuest: Boolean = false, localChoice: String? = null): String? {
        val owner = preferenceContext()
        val version = owner.intent
        val profile = loadMemberProfile() ?: return null
        if (!ownsPreferences(owner, version)) return null
        return syncPreferredLocale(currentLocale, profile, isGuest, version, owner.token, localChoice)
    }

    /** 늦은 복원 응답보다 이 세션에서 선택한 언어를 우선한다. */
    suspend fun syncPreferredLocale(
        currentLocale: String, profile: MemberProfile, isGuest: Boolean = false,
        intentVersion: Long = preferenceContext().intent, token: String? = DokiSession.accessToken,
        localChoice: String? = null,
    ): String? = withContext(Dispatchers.IO) {
        val owner = preferenceContext()
        owner.mutex.withLock {
            if (owner.token != token || !ownsPreferences(owner, intentVersion)) return@withLock null
            val savedLocale = profile.preferredLocale?.takeIf { contentLocaleFor(it) != null }
            val selected = owner.selectedLocale ?: localChoice?.takeIf { contentLocaleFor(it) != null }
            val locale = selected ?: if (isGuest) currentLocale else savedLocale ?: currentLocale
            val content = contentLocaleFor(locale) ?: return@withLock null
            val saved = runCatching {
                if (profile.contentLocale != content || owner.dirty) patchLocale(owner, intentVersion, "content_locale", content)
                if (!isGuest && (savedLocale == null || selected != null && savedLocale != selected)) {
                    patchLocale(owner, intentVersion, "preferred_locale", locale)
                }
            }.onFailure {
                if (isGuest && it.message?.startsWith("HTTP 404:") == true) guestLocalePatchUnsupported = true
            }.isSuccess
            if (saved && ownsPreferences(owner, intentVersion)) {
                owner.dirty = false
                locale
            } else null
        }
    }

    suspend fun deleteAccount(): Boolean = withContext(Dispatchers.IO) {
        ensureGuestSession()
        runCatching { client.delete("/api/v1/members/me"); true }
            .getOrDefault(false)
    }

    /*
     * 홈 탭(`android.home_enabled`). 셋 다 실패하면 null — 화면이 "없다"와 "못 받았다"를 가른다
     * (배너는 숨기고, 목록은 다시 시도를 띄운다).
     */

    /** `GET /api/v1/home/banners`. 빈 목록이면 배너 칸을 숨긴다. */
    suspend fun loadHomeBanners(): List<com.dokilabs.android.data.HomeBanner>? = withContext(Dispatchers.IO) {
        // 게스트 발급도 runApi 안에서 — 오프라인이면 UnknownHostException 이 홈 화면 밖으로 새어 앱이 죽었다.
        runApi("home banners") {
            ensureGuestSession()
            parseHomeBanners(JSONObject(client.get("/api/v1/home/banners", mapOf("locale" to contentLocaleFor(selectedUILocale())))))
        }
    }

    /** `GET /api/v1/characters/categories`. 칩 줄('전체' 글자 + 서버 칩). */
    suspend fun loadCharacterCategories(): com.dokilabs.android.data.CharacterCategories? = withContext(Dispatchers.IO) {
        runApi("character categories") {
            ensureGuestSession()
            parseCharacterCategories(
                JSONObject(client.get("/api/v1/characters/categories", mapOf("locale" to contentLocaleFor(selectedUILocale())))),
                fallbackAllLabel = LocaleStore.text("전체", "All"),
            )
        }
    }

    /**
     * `GET /api/v1/characters` — 홈 캐릭터 소개 목록. [category] 가 null 이면 '전체'(칩 값을 보내지 않는다).
     * 카드 모양은 탐색 목록과 같아 [toCharacter] 로 읽고, 홈 전용 칸(tagline·badge)만 따로 든다.
     */
    suspend fun loadHomeCharacters(category: String?, sort: String? = null): List<com.dokilabs.android.data.HomeCharacterRow>? =
        withContext(Dispatchers.IO) {
            runApi("home characters") {
                ensureGuestSession()
                val page = JSONObject(client.get("/api/v1/characters", mapOf(
                    "locale" to contentLocaleFor(selectedUILocale()),
                    "limit" to "50",
                    "category" to category,
                    // "popular"(인기순, 서버가 순위를 매김)·"new"(새로 온 순). 옛 서버는 모르는 값을 무시한다.
                    "sort" to sort,
                )))
                val rows = page.optJSONArray("characters").orEmpty()
                val seen = mutableSetOf<String>()
                (0 until rows.length()).mapNotNull { index ->
                    val row = rows.optJSONObject(index) ?: return@mapNotNull null
                    val character = row.toCharacter(index)
                    if (!seen.add(character.id)) return@mapNotNull null
                    val (tagline, badge) = parseHomeCardExtras(row)
                    val (rank, rankChange) = parseHomeRank(row)
                    com.dokilabs.android.data.HomeCharacterRow(character, tagline, badge, rank, rankChange)
                }
            }
        }

    /** 배너가 가리킨 캐릭터. 홈 목록에 없을 때만 부른다. 못 받으면 null. */
    suspend fun loadCharacter(characterId: String): DokiCharacter? = withContext(Dispatchers.IO) {
        ensureGuestSession()
        runApi("character") { fetchCharacterProfile(characterId) }
    }

    suspend fun loadNotices(): List<NoticeItem> = withContext(Dispatchers.IO) {
        runApi("notices") {
            val rows = JSONObject(client.get("/api/v1/notices")).optJSONArray("notices").orEmpty()
            (0 until rows.length()).mapNotNull { index ->
                val row = rows.optJSONObject(index) ?: return@mapNotNull null
                NoticeItem(
                    id = row.optInt("id", index),
                    title = row.optString("title"),
                    body = row.optString("body"),
                    isPinned = row.optBoolean("is_pinned"),
                    createdAt = row.optString("created_at"),
                )
            }
        }.orEmpty()
    }

    /**
     * 크레딧 상품 목록(`GET /api/v1/credits/packages`). 안드로이드라고 밝혀야(`X-Client-Platform`)
     * 서버가 항목마다 Play 상품 ID(`store_product_id`)를 붙인다. 조회 실패는 호출자에게 전달한다.
     */
    suspend fun loadCreditPackages(): List<com.dokilabs.android.billing.CreditPackage> = withContext(Dispatchers.IO) {
        run {
            val rows = JSONObject(client.get("/api/v1/credits/packages", headers = mapOf("X-Client-Platform" to "android")))
                .getJSONArray("packages")
            (0 until rows.length()).mapNotNull { index ->
                val row = rows.optJSONObject(index) ?: return@mapNotNull null
                com.dokilabs.android.billing.CreditPackage(
                    id = row.optInt("id"),
                    credits = row.optInt("credits"),
                    storeProductId = row.optStringOrNull("store_product_id"),
                )
            }
        }
    }

    /**
     * Play 구매 하나를 서버에 넘겨 크레딧을 받는다(`POST /api/v1/payments/iap/google`).
     * 서버가 영수증을 Google 에 확인하고 지급한다. 같은 토큰을 다시 보내면 `already_granted`.
     * 실패는 예외 그대로 던진다 — 부르는 쪽이 **소비하지 않고** 다음 복구 때 다시 보낸다.
     */
    suspend fun verifyGooglePurchase(productId: String, purchaseToken: String): com.dokilabs.android.billing.IapGrant =
        withContext(Dispatchers.IO) {
            val response = JSONObject(
                client.post(
                    "/api/v1/payments/iap/google",
                    JSONObject().put("product_id", productId).put("purchase_token", purchaseToken).toString(),
                    headers = mapOf("X-Client-Platform" to "android"),
                ),
            )
            com.dokilabs.android.billing.IapGrant(
                status = response.optString("status"),
                creditsGranted = response.optInt("credits_granted"),
                balance = if (response.has("balance") && !response.isNull("balance")) response.optInt("balance") else null,
            )
        }

    suspend fun loadSubscriptionCatalog(): com.dokilabs.android.billing.SubscriptionCatalog = withContext(Dispatchers.IO) {
        val response = JSONObject(client.get("/api/v1/subscriptions/catalog"))
        val rows = response.optJSONArray("plans") ?: org.json.JSONArray()
        val plans = (0 until rows.length()).map { i ->
            val row = rows.getJSONObject(i)
            com.dokilabs.android.billing.SubscriptionPlan(
                productId = row.getString("product_id"), title = row.getString("title"),
                dailyMessages = row.getInt("daily_messages"), dailyCallSeconds = row.getInt("daily_call_seconds"),
                monthlyCredits = row.getInt("monthly_credits"), basePlanId = row.getString("base_plan_id"),
            )
        }
        com.dokilabs.android.billing.SubscriptionCatalog(plans, response.optInt("message_credit_price"), response.optInt("call_minute_credit_price"))
    }

    suspend fun loadSubscriptionStatus(): com.dokilabs.android.billing.SubscriptionStatus = withContext(Dispatchers.IO) {
        val row = JSONObject(client.get("/api/v1/subscriptions/me"))
        com.dokilabs.android.billing.SubscriptionStatus(row.optBoolean("active"), row.optInt("remaining_messages"),
            row.optInt("remaining_seconds"), row.optStringOrNull("valid_until"), row.optBoolean("auto_renewing"),
            planCode = row.optStringOrNull("plan_code"), dailyMessages = row.optInt("daily_messages"), dailySeconds = row.optInt("daily_seconds"))
    }

    /** 구독 결제 준비. `change` 가 "upgrade" 면 지금 구독을 상위 플랜으로 바꾸는 결제다(옛 서버는 null). */
    suspend fun prepareGoogleSubscription(productId: String, termsDocumentId: Int): com.dokilabs.android.billing.SubscriptionPrepared = withContext(Dispatchers.IO) {
        val row = JSONObject(client.post("/api/v1/subscriptions/google/prepare", JSONObject().put("product_id", productId).put("terms_document_id", termsDocumentId).toString()))
        com.dokilabs.android.billing.SubscriptionPrepared(row.getString("account_id"), row.optStringOrNull("change"))
    }

    suspend fun verifyGoogleSubscription(purchaseToken: String): Unit = withContext(Dispatchers.IO) {
        val response = JSONObject(client.post("/api/v1/subscriptions/google/verify", JSONObject().put("purchase_token", purchaseToken).toString()))
        check(response.optString("status") in listOf("synced", "superseded_sync")) { "SUBSCRIPTION_VERIFY_INCOMPLETE" }
    }

    suspend fun loadAppConfig(): Map<String, String> = withContext(Dispatchers.IO) {
        runApi("app config") {
            val row = JSONObject(client.get("/api/v1/app/config"))
            row.keys().asSequence().associateWith { row.optString(it) }
        }.orEmpty()
    }

    /** 마케팅 수신 동의 여부. 동의 기록이 없으면 null. */
    suspend fun loadMarketingOptIn(): Boolean? = withContext(Dispatchers.IO) {
        runApi("consent") {
            JSONObject(client.get("/api/v1/members/me/consent"))
                .optJSONObject("consent")?.optBoolean("marketing_opt_in")
        }
    }

    /**
     * 마케팅 수신 동의를 바꾼다.
     *
     * `source` 는 '어디서 동의했는가'라는 증빙이라 안드로이드는 android 로 보낸다 —
     * web 으로 적어 두면 기록이 사실과 달라진다(서버 053 마이그레이션에서 값을 열었다).
     */
    suspend fun updateMarketingOptIn(optIn: Boolean): Boolean = withContext(Dispatchers.IO) {
        runCatching {
            client.patch(
                "/api/v1/members/me/consent/marketing",
                JSONObject().put("marketing_opt_in", optIn).put("source", "android").toString(),
            )
            true
        }.getOrElse {
            Log.w(TAG, "marketing consent failed: ${it.message}", it)
            false
        }
    }

    /** 가입·재동의 시 필수 약관 버전과 선택 마케팅 동의를 서버 증빙으로 남긴다. */
    suspend fun acceptConsent(termsVersion: Int, marketingOptIn: Boolean): Boolean =
        withContext(Dispatchers.IO) {
            runCatching {
                client.put(
                    "/api/v1/members/me/consent",
                    JSONObject()
                        .put("terms_version", termsVersion)
                        .put("marketing_opt_in", marketingOptIn)
                        .put("source", "android")
                        .put("locale", selectedUILocale())
                        .put("jurisdiction", "GLOBAL")
                        .toString(),
                )
                true
            }.getOrElse {
                Log.w(TAG, "required consent failed: ${it.message}", it)
                false
            }
        }

    /**
     * 재동의 기준 버전. 서버 `/api/v1/terms` 의 `consent_version` 이 원본이다.
     *
     * 이 값이 올라가면 이미 동의한 사람도 다시 받아야 한다 — 약관이 바뀐 것이므로
     * 예전 동의는 지금 약관에 대한 동의가 아니다(iOS `ConsentStore.serverVersion`).
     */
    suspend fun loadConsentVersion(): Int? = withContext(Dispatchers.IO) {
        runApi("consent version") {
            JSONObject(client.get(localizedTermsPath())).optInt("consent_version", 0)
        }?.takeIf { it > 0 }
    }

    /** 서버에 현재 필수 약관 동의가 실제로 기록되어 있는지 확인한다. */
    suspend fun hasCurrentConsent(termsVersion: Int): Boolean? = withContext(Dispatchers.IO) {
        runApi("required consent") {
            val response = JSONObject(client.get("/api/v1/members/me/consent"))
            val consent = response.optJSONObject("consent") ?: return@runApi false
            consent.optInt("terms_version", 0) >= termsVersion &&
                consent.optString("required_terms_agreed_at").isNotBlank()
        }
    }

    /** 모닝콜 예약은 서버에서 읽으며, 조회 실패와 빈 목록을 구분한다. */
    suspend fun loadMorningCalls(): Map<String, com.dokilabs.android.data.MorningCallSchedule>? = withContext(Dispatchers.IO) {
        runApi("morning call list") {
            val rows = JSONObject(client.get("/api/v1/me/morning-calls")).getJSONArray("schedules")
            buildMap {
                for (index in 0 until rows.length()) {
                    val row = rows.getJSONObject(index)
                    if (row.getBoolean("enabled")) put(
                        row.getInt("character_id").toString(),
                        com.dokilabs.android.data.MorningCallSchedule.fromJson(row),
                    )
                }
            }
        }
    }

    suspend fun saveMorningCall(characterId: String, schedule: com.dokilabs.android.data.MorningCallSchedule): Boolean = withContext(Dispatchers.IO) {
        if (characterId.toIntOrNull() == null) return@withContext false
        val minute = schedule.minuteOfDay
        runApi("morning call save") {
            client.put("/api/v1/characters/$characterId/morning-call", JSONObject()
                .put("hour", minute / 60).put("minute", minute % 60)
                .put("timezone", java.util.TimeZone.getDefault().id)
                .put("weekdays", com.dokilabs.android.data.MorningCallSchedule.weekdaysJson(schedule.weekdays))
                .put("enabled", true).toString())
            true
        } ?: false
    }

    suspend fun removeMorningCall(characterId: String): Boolean = withContext(Dispatchers.IO) {
        if (characterId.toIntOrNull() == null) return@withContext false
        runApi("morning call remove") { client.delete("/api/v1/characters/$characterId/morning-call"); true } ?: false
    }

    suspend fun loadTerms(): List<TermsDocument> = withContext(Dispatchers.IO) {
        runApi("terms") {
            val response = JSONObject(client.get(localizedTermsPath()))
            // 요청 언어 문서가 없을 때 내려오는 한국어 폴백을 영문 약관으로 표시하지 않는다.
            // 서버가 게시 전 언어(zh-HK)에 대신 보내는 영어 약관은 받는다.
            if (!acceptsTermsLocale(selectedUILocale(), response.optString("locale"))) return@runApi emptyList()
            val rows = response.optJSONArray("documents").orEmpty()
            (0 until rows.length()).mapNotNull { index ->
                val row = rows.optJSONObject(index) ?: return@mapNotNull null
                TermsDocument(
                    id = if (row.has("id")) row.optInt("id").takeIf { it > 0 } else null,
                    key = row.optString("doc_key", "document-$index"),
                    version = row.optInt("version"),
                    title = row.optString("title"),
                    body = row.optString("body"),
                )
            }
        }.orEmpty()
    }

    suspend fun loadBlockedCharacters(): List<BlockedCharacter> = withContext(Dispatchers.IO) {
        ensureGuestSession()
        runApi("blocked characters") {
            val rows = JSONObject(client.get("/api/v1/members/me/blocks")).optJSONArray("blocks").orEmpty()
            (0 until rows.length()).mapNotNull { index ->
                val row = rows.optJSONObject(index) ?: return@mapNotNull null
                BlockedCharacter(row.optInt("character_id"), row.optStringOrNull("name"))
            }
        }.orEmpty()
    }

    suspend fun unblockCharacter(characterId: Int): Boolean = withContext(Dispatchers.IO) {
        ensureGuestSession()
        runCatching { client.delete("/api/v1/characters/$characterId/block"); true }
            .getOrDefault(false)
    }

    suspend fun blockCharacter(characterId: Int): Boolean = withContext(Dispatchers.IO) {
        ensureGuestSession()
        runCatching { client.post("/api/v1/characters/$characterId/block"); true }
            .getOrDefault(false)
    }

    suspend fun reportShort(shortId: Int, reason: String, detail: String): Boolean =
        reportContent("shorts", shortId, reason, detail)

    /** AI 발화 신고. 대화 한 마디 단위다(iOS 채팅방의 길게 누르기). */
    suspend fun reportMessage(messageId: Int, reason: String, detail: String): Boolean =
        reportContent("message", messageId, reason, detail)

    suspend fun reportCharacter(characterId: Int, reason: String, detail: String): Boolean =
        reportContent("character", characterId, reason, detail)

    /**
     * 통화 중 AI 발화 신고. 통화 대답도 대화방과 같은 대화(`/conversations/{id}/messages`)에 쌓이므로,
     * 마지막 대답 문장을 담은 AI 메시지를 찾아 그 메시지로 신고한다(서버 대상은 message·shorts·gallery·character
     * 뿐이라 통화 자체를 가리킬 수 없다). 못 찾으면 캐릭터 신고로 접수하고 통화 기록을 detail·snapshot 에 싣는다.
     */
    suspend fun reportCallUtterance(
        characterId: String,
        utterance: String?,
        transcript: String,
        reason: String,
        detail: String,
    ): Boolean {
        val spoken = utterance?.trim().orEmpty()
        val messageId = if (spoken.isEmpty()) null else runCatching { fetchMessages(characterId) }.getOrNull()
            ?.lastOrNull { !it.fromMe && it.kind == MessageKind.Normal && (it.text.contains(spoken) || spoken.contains(it.text)) }
            ?.id
        if (messageId != null) return reportContent("message", messageId, reason, detail, snapshot = spoken)
        val id = characterId.toIntOrNull() ?: return false
        val record = transcript.takeLast(1800)
        return reportContent("character", id, reason,
            listOf(detail.trim(), "[통화 중 신고] $record").filter { it.isNotBlank() }.joinToString("\n\n").take(2000),
            snapshot = record)
    }

    private suspend fun reportContent(
        targetType: String,
        targetId: Int,
        reason: String,
        detail: String,
        snapshot: String? = null,
    ): Boolean =
        withContext(Dispatchers.IO) {
            ensureGuestSession()
            runCatching {
                client.post(
                    "/api/v1/reports",
                    JSONObject()
                        .put("target_type", targetType)
                        .put("target_id", targetId)
                        .put("reason", reason)
                        .apply { if (detail.isNotBlank()) put("detail", detail) }
                        .apply { if (!snapshot.isNullOrBlank()) put("snapshot", snapshot.take(4000)) }
                        .toString(),
                )
                true
            }.getOrDefault(false)
        }

    /**
     * 카카오가 준 access token 을 회원 세션으로 바꾼다.
     *
     * 서버가 `https://kapi.kakao.com/v2/user/me` 로 그 토큰을 검증하므로(iOS 와 같은 경로),
     * 앱은 SDK 가 준 토큰을 그대로 넘기기만 하면 된다.
     *
     * 게스트로 둘러보던 중에 로그인하면 게스트 토큰이 남아 있다 — 먼저 지우고 회원 토큰을
     * 넣는다. 남겨 두면 다음 요청이 어느 쪽으로 나갈지 순서에 따라 갈린다.
     */
    suspend fun signInWithKakao(kakaoAccessToken: String): Boolean =
        exchangeSocialToken(
            DokiEndpoints.AUTH_KAKAO,
            JSONObject().put("access_token", kakaoAccessToken),
            "kakao",
        )

    /** 구글 ID 토큰을 회원 세션으로 바꾼다. 서버가 토큰의 aud·서명을 검증한다. */
    suspend fun signInWithGoogle(idToken: String): Boolean =
        exchangeSocialToken(DokiEndpoints.AUTH_GOOGLE, JSONObject().put("id_token", idToken), "google")

    /**
     * 마지막 소셜 로그인이 **신규 가입**이었는가. 프로필 첫 설정 게이트가 읽는다.
     *
     * 닉네임 유무만 보면 기존 계정도 재로그인 때마다 붙잡힌다 — 기존 계정은
     * [설정 > 계정 설정 > 프로필 수정]으로 언제든 채울 수 있으니 가입 때 한 번이면 된다
     * (iOS `AuthManager.needsProfileSetup` 과 같은 규칙).
     */
    var lastSignInWasNewUser: Boolean = false
        private set

    private suspend fun exchangeSocialToken(
        path: String,
        body: JSONObject,
        provider: String,
    ): Boolean = withContext(Dispatchers.IO) {
        runCatching {
            val response = JSONObject(client.post(path, body.toString()))
            val token = response.optString("access_token").takeIf { it.isNotBlank() }
                ?: return@runCatching false
            lastSignInWasNewUser = response.optBoolean("is_new_user", false)
            // 서버가 신규 회원을 만들었으면 가입, 아니면 로그인(Firebase Analytics).
            if (lastSignInWasNewUser) com.dokilabs.android.Track.signUp(provider) else com.dokilabs.android.Track.login(provider)
            // 게스트로 둘러보던 중이면 그 토큰이 남아 있다. 먼저 지우고 회원 토큰을 넣는다 —
            // 남겨 두면 다음 요청이 어느 쪽으로 나갈지 순서에 따라 갈린다.
            DokiSession.update(null)
            DokiSession.update(token, member = true)
            Log.i(TAG, "$provider session ready")
            true
        }.getOrElse {
            Log.w(TAG, "$provider sign-in failed: ${it.message}", it)
            false
        }
    }

    private fun ensureGuestSession() {
        if (!DokiSession.accessToken.isNullOrBlank()) return
        val response = JSONObject(client.post(DokiEndpoints.AUTH_GUEST))
        DokiSession.installGuestIfEmpty(response.optString("access_token"))
        Log.i(TAG, "guest session ready")
    }

    /**
     * 탐색 캐릭터 전부. 서버 한도(50)로 받고 `next_cursor` 를 따라간다.
     *
     * 예전에는 20명을 한 번 받고 끝이어서, 21번째 캐릭터부터는 앱에 영영 나오지 않았다.
     */
    private fun fetchExplore(): List<DokiCharacter> {
        val result = mutableListOf<DokiCharacter>()
        val seenIds = mutableSetOf<String>()
        val visited = mutableSetOf<String>()
        var cursor: String? = null
        var pages = 0
        do {
            val page = JSONObject(client.get(DokiEndpoints.EXPLORE, mapOf("limit" to "50", "cursor" to cursor, "locale" to contentLocaleFor(selectedUILocale()))))
            val characters = page.optJSONArray("characters").orEmpty()
            for (index in 0 until characters.length()) {
                val character = characters.optJSONObject(index)?.toCharacter(result.size) ?: continue
                if (seenIds.add(character.id)) result += character
            }
            cursor = page.optStringOrNull("next_cursor")
            pages += 1
        } while (cursor != null && visited.add(cursor) && pages < EXPLORE_MAX_PAGES)
        Log.i(TAG, "explore loaded count=${result.size} pages=$pages")
        return result
    }

    /**
     * 다음 장을 가리키는 커서. null 이면 더 없다.
     *
     * 예전에는 12편을 한 번 받고 끝이었다. 서버에는 수십 편이 있는데 화면에는 늘 12칸만
     * 깔려서, 볼 것이 없는 앱처럼 보였다.
     */
    private val SHORTS_SKIP_EMPTY_PAGES = 5
    private val shortsPageMutex = Mutex()
    private var shortsCursor: String? = null
    private var shortsHasMore: Boolean = true
    /** 마지막 전체 피드 응답의 `guest_limited`. 캐릭터별 목록은 건드리지 않는다. */
    private var shortsGuestLimited: Boolean = false

    /**
     * 다음 장을 받아 온다. 더 없으면 빈 목록. 첫 장은 loadHome 이 받는다.
     *
     * 앱은 성인 편을 걸러 내므로(StorePolicy) 한 장이 통째로 걸러져 빈 목록이 될 수 있다.
     * 그때 "끝났다"로 보면 서버에 더 있는데도 멈춘다 — 보일 편이 나올 때까지 몇 장 더 넘긴다.
     */
    suspend fun loadMoreShorts(characters: List<DokiCharacter>): List<ShortItem> =
        withContext(Dispatchers.IO) {
            shortsPageMutex.withLock {
                var pages = 0
                var items = emptyList<ShortItem>()
                while (items.isEmpty() && shortsHasMore && pages < SHORTS_SKIP_EMPTY_PAGES) {
                    items = fetchShorts(characters, cursor = shortsCursor)
                    pages += 1
                }
                items
            }
        }

    /**
     * 칩으로 거른 쇼츠(`GET /shorts?category=`). 전체 피드의 커서와 섞지 않고 한 번에 받는다.
     * 못 받으면 null — 화면이 전체 목록으로 돌아간다.
     */
    suspend fun loadShortsInCategory(category: String, characters: List<DokiCharacter>): List<ShortItem>? =
        withContext(Dispatchers.IO) {
            ensureGuestSession()
            runApi("shorts category") {
                val out = mutableListOf<ShortItem>()
                var cursor: String? = null
                var pages = 0
                do {
                    val page = JSONObject(client.get(DokiEndpoints.SHORTS, mapOf(
                        "limit" to "50",
                        "category" to category,
                        "cursor" to cursor,
                        "locale" to contentLocaleFor(selectedUILocale()),
                    )))
                    val rows = page.optJSONArray("shorts").orEmpty()
                    (0 until rows.length()).forEach { index ->
                        val row = rows.optJSONObject(index) ?: return@forEach
                        val id = row.optInt("character_id", 0).toString()
                        val character = characters.firstOrNull { it.id == id } ?: row.toCharacter(index)
                        val item = row.toShortItem(index, character)
                        if (StorePolicy.allows(item)) out += item
                    }
                    cursor = page.optStringOrNull("next_cursor")
                    pages += 1
                } while (cursor != null && pages < SHORTS_SKIP_EMPTY_PAGES)
                out.distinctBy { it.id }
            }
        }

    /** 서버에 다음 장이 남았는가. 화면은 이것으로 "끝"을 판단한다(받은 편 수가 아니라). */
    fun hasMoreShorts(): Boolean = shortsHasMore

    /**
     * 통화 한 판을 연다. iOS `CallSessionAPI.start`.
     *
     * 이 판의 `callId` 가 있어야 끝낼 때 정산이 된다. 없으면 결과를 저장할 데가 없다.
     */
    suspend fun startCall(characterId: String, acceptedCreditPrice: Int? = null): CallStartResult = withContext(Dispatchers.IO) {
        try {
            ensureGuestSession()
            val owner = preferenceContext()
            var restored: String?
            do {
                val restoringVersion = owner.intent
                restored = restorePreferredLocale(selectedUILocale(), isGuest = !DokiSession.isMember, localChoice = LocaleStore.explicit())
                check(ownsPreferences(owner)) { "call locale owner changed" }
            } while (restored == null && restoringVersion != owner.intent)
            val guestWithoutLocalePatch = !DokiSession.isMember && guestLocalePatchUnsupported
            check(restored != null || guestWithoutLocalePatch) { "call locale could not be synchronized" }
            owner.mutex.withLock {
                // 새 통화만 계정 복원과 언어 저장을 기다린다. 기존 run/turn 복구는 그대로 읽는다.
                while (true) {
                    ensureActive()
                    val version = owner.intent
                    val locale = owner.selectedLocale ?: restored
                    // 구버전 서버에 언어 변경 API가 없더라도 게스트의 텍스트 통화는 열어 둔다.
                    if (!guestWithoutLocalePatch) {
                        val content = requireNotNull(contentLocaleFor(requireNotNull(locale)))
                        try {
                            patchLocale(owner, version, "content_locale", content)
                        } catch (failure: java.io.IOException) {
                            if (DokiSession.isMember || failure.message?.startsWith("HTTP 404:") != true) throw failure
                            guestLocalePatchUnsupported = true
                        }
                    }
                    if (!ownsPreferences(owner, version)) continue
                    // 폰에서 고른 언어가 없어 계정 언어로 통화한다 — 화면 글자도 그 언어로 맞춘다.
                    // 그대로 두면 화면은 폰 언어, 캐릭터 말은 계정 언어로 섞여 나온다.
                    if (locale != null && LocaleStore.explicit() == null && locale != LocaleStore.current()) {
                        LocaleStore.select(locale)
                    }
                    val row = JSONObject(client.post("/api/v1/conversations/$characterId/calls", JSONObject().apply { acceptedCreditPrice?.let { put("credit_consent_per_minute", it) } }.toString(), accessToken = owner.token))
                    val id = row.optInt("call_id")
                    // resumed: 나갔던 판으로 돌아왔다. 첫 마디는 이미 들었으니 화면이 전사로 되살린다.
                    // billing: 여자친구 통화면 첫 1분을 시작할 때 이미 냈고, 언제까지 냈는지가 온다.
                    return@withLock if (id > 0) CallStartResult.Started(
                        id,
                        resumed = row.optBoolean("resumed", false),
                        billing = CallBilling.parse(row.optJSONObject("billing")),
                    ) else CallStartResult.Failed
                }
                @Suppress("UNREACHABLE_CODE")
                CallStartResult.Failed
            }
        } catch (t: Throwable) {
            runCatching { Log.w(TAG, "call start API failed: ${t.message}", t) }
            // 게스트가 체험 분량을 다 썼다. 다른 실패와 섞으면 "통화가 안 된다"로 보이고,
            // 정작 가입하면 된다는 것을 알릴 수 없다(iOS `CallSessionError.guestLimitReached`).
            guestCallLimitFrom(t.message)?.let { CallStartResult.GuestLimit(it) }
                ?: ContentLock.reasonFromFailure(t.message)?.let { CallStartResult.Locked(it) }
                ?: voiceLanguageUnavailableFrom(t.message)
                ?: callCreditConsentFrom(t.message)?.let { CallStartResult.CreditConsent(it) }
                ?: insufficientCreditFrom(t.message)?.let { CallStartResult.CreditShort(it) }
                ?: CallStartResult.Failed
        }
    }

    /**
     * 통화를 끝내고 미션 성패를 알린다. iOS `CallSessionAPI.end`.
     *
     * 판정은 서버가 한다 — 앱이 보내는 `mission_cleared` 는 "고백했다"는 사실일 뿐이고,
     * 돌아오는 값이 정본이다. 나눈 이야기가 모자라면 고백해도 실패로 돌아온다.
     */
    /** 캐릭터가 먼저 건넨 한마디. [token] 은 다음 발화의 asides 로 그대로 싣는다. */
    data class CallReaction(val dialogue: String, val token: String, val remaining: Int?)

    /**
     * 사용자 행동을 보고 캐릭터가 먼저 한마디 건넨다(`POST /calls/{id}/reaction`). 턴을 쓰지 않는다.
     * 거절(간격·횟수·진행 중 턴·꺼짐)이나 실패는 조용히 null — 사용자에게 보이지 않는다.
     */
    suspend fun callReaction(
        callId: Int,
        observation: String,
        ttsClientId: String?,
        /** 여자친구 통화의 이용권이 끝났고 크레딧도 없다(402). 이것만은 조용히 넘기지 않는다. */
        onCreditShort: () -> Unit = {},
    ): CallReaction? =
        withContext(Dispatchers.IO) {
            runCatching {
                ensureGuestSession()
                val payload = JSONObject().put("observation", JSONObject(observation))
                if (!ttsClientId.isNullOrBlank()) payload.put("tts_client_id", ttsClientId)
                val row = JSONObject(client.post("/api/v1/calls/$callId/reaction", payload.toString(), timeoutSeconds = 25))
                val dialogue = row.optString("dialogue").trim()
                val token = row.optString("aside_token").trim()
                if (dialogue.isEmpty() || token.isEmpty()) null
                else CallReaction(dialogue, token, if (row.isNull("remaining")) null else row.optInt("remaining"))
            }.getOrElse { error ->
                if (com.dokilabs.android.BuildConfig.DEBUG) Log.d(TAG, "call reaction skipped: ${error.message}")
                if (insufficientCreditFrom(error.message) != null) onCreditShort()
                null
            }
        }

    /**
     * 여자친구 통화의 다음 1분을 산다(`POST /calls/{id}/tick`). 이용권이 남았으면 서버는 차감 없이
     * 지금 값을 돌려준다. 과금 없는 통화면 `per_minute: 0`·`billed_until: null`.
     */
    suspend fun tickCall(callId: Int, acceptedCreditPrice: Int? = null): CallTickResult = withContext(Dispatchers.IO) {
        try {
            ensureGuestSession()
            val row = JSONObject(client.post("/api/v1/calls/$callId/tick", JSONObject().apply { acceptedCreditPrice?.let { put("credit_consent_per_minute", it) } }.toString(), timeoutSeconds = 15))
            CallBilling.parse(row)?.let { CallTickResult.Ok(it) } ?: CallTickResult.Failed
        } catch (cancelled: kotlinx.coroutines.CancellationException) {
            throw cancelled
        } catch (error: Exception) {
            Log.w(TAG, "call tick failed: ${error.message}")
            callCreditConsentFrom(error.message)?.let { CallTickResult.CreditConsent(it) }
                ?: insufficientCreditFrom(error.message)?.let { CallTickResult.CreditShort(it) } ?: CallTickResult.Failed
        }
    }

    suspend fun endCall(callId: Int, missionCleared: Boolean): CallOutcome? =
        withContext(Dispatchers.IO) {
            ensureGuestSession()
            // 503 CHAT_SETTLEMENT_UNAVAILABLE 은 **정산 거부**다(나눈 이야기가 모자람 등).
            // 실패로 접어 올린다 — 여기서 null 을 주면 호출부가 '서버가 조용하다'로 읽고
            // 앱의 추측(성공)을 쓴다. 거부를 성공으로 바꾸면 거짓말이 된다.
            runCatching {
                val row = JSONObject(
                    client.post(
                        "/api/v1/calls/$callId/end",
                        JSONObject().put("mission_cleared", missionCleared).toString(),
                        timeoutSeconds = SEND_MESSAGE_TIMEOUT_SECONDS,
                    ),
                )
                CallOutcome(
                    missionCleared = row.optBoolean("mission_cleared", missionCleared),
                    stage = row.optInt("stage", 0),
                    resultVideoUrl = row.optStringOrNull("result_video_url"),
                    finalDialogue = row.optStringOrNull("final_dialogue"),
                    settled = true,
                )
            }.getOrElse { error ->
                Log.w(TAG, "call end 실패", error)
                val refused = error.message?.contains("CHAT_SETTLEMENT_UNAVAILABLE") == true
                if (refused) {
                    // 서버가 판정을 거부했다. 성공이라고 말할 근거가 없다.
                    CallOutcome(
                        missionCleared = false,
                        stage = 0,
                        resultVideoUrl = null,
                        finalDialogue = null,
                        settled = false,
                    )
                } else {
                    null  // 망 오류 등 — 호출부가 앱의 추측을 쓴다
                }
            }
        }

    /**
     * 통화 도중 나갔다. **판정 없이 판만 닫는다.** iOS `CallSessionAPI.abandon`.
     *
     * `end` 와 나뉘는 이유는 결과다. 나간 판을 정산하면 나눈 이야기가 모자라 언제나
     * 실패가 되는데, 사용자는 "여기서 그만한다"고 했지 "졌다"고 하지 않았다.
     *
     * 실패해도 알리지 않는다 — 이미 나가는 중인데 여기서 오류를 띄우면 나가지도 못한다.
     */
    suspend fun abandonCall(callId: Int) = withContext(Dispatchers.IO) {
        runCatching { client.post("/api/v1/calls/$callId/abandon") }
        Unit
    }

    /**
     * "처음부터 다시" — 판이 **닫힌 걸 확인**해야 한다. 닫히기 전에 새로 걸면 서버가 같은 판을
     * 돌려줘 또 이어진다(웹 `callApi.abandonAndWait`). 실패하면 false.
     */
    suspend fun abandonCallAndWait(callId: Int): Boolean = withContext(Dispatchers.IO) {
        runCatching { ensureGuestSession(); client.post("/api/v1/calls/$callId/abandon") }.isSuccess
    }

    /**
     * 통화 화면을 떠난다. **판은 닫지 않는다**(웹 `callApi.leave`). 서버는 통화를 active 로,
     * run 을 열린 채로 두고, 다음 `start` 가 같은 판으로 돌아와 남은 턴을 잇는다(이어하기).
     *
     * 화면이 닫히며 그 화면의 코루틴도 접히므로 저장소 수명의 스코프에서 보낸다. 응답은 기다리지
     * 않는다 — 유실돼도 다음 진입은 어차피 같은 통화로 돌아간다.
     */
    fun leaveCall(callId: Int) {
        backgroundScope.launch { runCatching { client.post("/api/v1/calls/$callId/leave") } }
    }

    /** `GET /calls/{id}` 의 run 세션(전사·남은 턴·호감도). 못 읽으면 null — 화면은 입력부터 잇는다. */
    suspend fun fetchCallSession(callId: Int): CallResumeSession? = withContext(Dispatchers.IO) {
        runCatching {
            ensureGuestSession()
            parseCallResumeSession(JSONObject(client.get("/api/v1/calls/$callId")))
        }.getOrElse { error ->
            Log.w(TAG, "call detail 실패", error)
            null
        }
    }

    /**
     * 이 캐릭터와 이어서 할 수 있는 열린 판(웹 `CallStagePickerPage` 와 같은 판단). 대화 목록의
     * `active_call` 을 보고, 그 판의 세션에 내 발화가 있고 run 이 살아 있을 때만 돌려준다.
     * 확인 못 하면 null — 평소대로 시작해도 서버가 같은 판을 돌려준다.
     */
    suspend fun findResumableCall(characterId: String): ResumableCall? = withContext(Dispatchers.IO) {
        runCatching {
            ensureGuestSession()
            val rows = JSONObject(client.get(DokiEndpoints.CONVERSATIONS, mapOf("locale" to contentLocaleFor(selectedUILocale())))).optJSONArray("conversations").orEmpty()
            val active = (0 until rows.length()).asSequence()
                .mapNotNull { rows.optJSONObject(it) }
                .firstOrNull { it.optInt("character_id", 0).toString() == characterId }
                ?.optJSONObject("active_call") ?: return@runCatching null
            val callId = active.optInt("call_id", 0).takeIf { it > 0 } ?: return@runCatching null
            val detail = JSONObject(client.get("/api/v1/calls/$callId"))
            val session = parseCallResumeSession(detail)?.takeIf { it.resumable } ?: return@runCatching null
            val stage = listOf(detail, active).firstNotNullOfOrNull { row ->
                if (row.has("mission_stage") && !row.isNull("mission_stage")) row.optInt("mission_stage") else null
            }
            ResumableCall(callId, stage, session.turnsRemaining)
        }.getOrNull()
    }

    /** 통화에 들어가기 전 넘겨 읽는 소개 한 장. iOS `StageIntroPage` 와 같은 필드다. */
    data class StageIntroPage(val page: Int, val title: String, val body: String?, val image: String?)

    /**
     * 웹툰 인트로의 패널 한 칸(독백·사진·전환). iOS `StageIntroPanel` 과 같은 필드다.
     *
     * 앱은 패널을 순서대로 그리는 렌더러다 — **모르는 `type` 은 조용히 건너뛴다**.
     * 서버가 종류를 늘려도 구버전 앱이 깨지지 않게 하는 계약이라 enum 으로 좁히지 않는다.
     */
    data class StageIntroChoice(val id: String, val text: String, val response: String, val responseType: String = "MESSAGE")
    data class StageIntroPresentation(
        val title: String, val subtitle: String, val relationship: String,
        val place: String, val time: String, val prologuePanelNos: List<Int>,
        /** `"photo_chat"` 이면 사진 채팅 화면(PhotoChatStory)으로 그린다. 없으면 기존 화면. */
        val layout: String? = null,
        /** 마지막에 그녀가 처음 건네는 한마디. 없으면 건너뛴다. */
        val endingLine: String? = null,
        /** 화면 속도 덮어쓰기 {키: ms}. 모르는 키는 무시한다. */
        val timing: Map<String, Int> = emptyMap(),
    )
    data class StageIntroPanel(
        val no: Int, val type: String, val text: String?, val image: String?,
        val choices: List<StageIntroChoice> = emptyList(),
        val presentation: StageIntroPresentation? = null, val label: String? = null, val actionText: String? = null,
        /** PHOTO 에만 온다 — 이 사진이 그녀의 카톡 프로필 사진(docs/specs/2026-10-14-stage-intro-tuning.md §3). */
        val profile: StageIntroProfile? = null,
    )
    /** 프로필 사진 위에 얹는 이름·상태 메시지. `name` 이 없으면 프로필로 읽지 않는다. */
    data class StageIntroProfile(val name: String, val status: String? = null)

    /**
     * 스테이지 카드 한 장이 쓰는 그림과 이야기. 영상이 없으면 사진으로 떨어진다.
     *
     * `story`·`intro` 는 소개 시트가 쓴다 — 문구를 서버가 내려주므로 앱 배포 없이
     * 고칠 수 있고, 비어 있으면 앱 안의 기본 문구로 떨어진다(iOS 와 같은 규칙).
     */
    data class StageArtwork(
        val photoUrl: String?,
        val previewUrl: String?,
        val story: String? = null,
        val intro: List<StageIntroPage> = emptyList(),
        /** 웹툰 인트로(독백+사진). 있으면 `intro` 대신 이걸 그린다 — 서버가 채우는 순간 전환된다. */
        val introPanels: List<StageIntroPanel> = emptyList(),
        /** 이 단계가 열려 있는가. 옷장(갈아입기)이 잠긴 카드를 눕히는 데 쓴다. */
        val unlocked: Boolean = true,
    )

    /**
     * 단계별 카드 그림. iOS `CallStagePickerView.applyArtwork` 와 같은 출처를 쓴다.
     *
     * 통화 중 대기 클립(`/call-clips`)이 아니라 **캐릭터 상세의 단계 미리보기**다 — 둘 다
     * 단계마다 다르지만 서로 다른 자산이고, 심사에 올라간 iOS 가 보여주는 쪽은 이것이다.
     */
    suspend fun fetchStageArtwork(characterId: String): Map<Int, StageArtwork> =
        withContext(Dispatchers.IO) {
            runApi("stage artwork") {
                val stages = JSONObject(client.get("/api/v1/characters/$characterId", mapOf("locale" to contentLocaleFor(selectedUILocale()))))
                    .optJSONArray("stages") ?: return@runApi emptyMap()
                recordStageLabels(characterId, stages)
                buildMap {
                    for (i in 0 until stages.length()) {
                        val row = stages.optJSONObject(i) ?: continue
                        val index = row.optInt("index", 0)
                        if (index == 0) continue
                        put(index, parseStageArtwork(row))
                    }
                }
            }.orEmpty()
        }

    /**
     * 이번 단계 통화 영상 전부를 받을 순서대로. 현재 무드의 대기 영상 다음에 턴에서
     * 선택될 반응 영상을 두고, 다른 무드 대기는 뒤로 보낸다.
     */
    suspend fun fetchCallClipUrls(characterId: String, stage: Int?): List<String> =
        withContext(Dispatchers.IO) {
            runApi("call clips") {
                val body = JSONObject(client.get("/api/v1/characters/$characterId/call-clips",
                    mapOf("stage" to stage?.toString())))
                fun urls(rows: org.json.JSONArray?): List<String> =
                    (0 until (rows?.length() ?: 0)).mapNotNull { rows?.optJSONObject(it)?.optStringOrNull("url") }
                val idle = body.optJSONObject("idle")
                val goodIdle = urls(idle?.optJSONArray("good"))
                val otherIdle = buildList {
                    idle?.keys()?.asSequence()?.filter { it != "good" }?.forEach { addAll(urls(idle.optJSONArray(it))) }
                }
                (goodIdle + urls(body.optJSONArray("reaction")) + urls(body.optJSONArray("followup")) + otherIdle).distinct()
            }.orEmpty()
        }

    /** 한 단계의 클립 세트 전체. 못 받으면 null. */
    suspend fun fetchCallClipSet(characterId: String, stage: Int?): CallClipSet? =
        withContext(Dispatchers.IO) {
            runApi("call clip set") {
                parseCallClipSet(JSONObject(client.get("/api/v1/characters/$characterId/call-clips",
                    mapOf("stage" to stage?.toString()))))
            }
        }

    private fun parseStageArtwork(row: JSONObject): StageArtwork {
        val introRows = row.optJSONArray("intro")
        val intro = (0 until (introRows?.length() ?: 0)).mapNotNull { j ->
            val pageRow = introRows?.optJSONObject(j) ?: return@mapNotNull null
            val title = pageRow.optStringOrNull("title") ?: return@mapNotNull null
            StageIntroPage(
                page = pageRow.optInt("page", j + 1),
                title = title,
                body = pageRow.optStringOrNull("body"),
                image = pageRow.optStringOrNull("image"),
            )
        }.sortedBy { it.page }
        val introPanels = parseStageIntroPanels(row.optJSONArray("intro_panels"))
        return StageArtwork(
            photoUrl = row.optStringOrNull("photo_url"),
            previewUrl = row.optStringOrNull("preview_url"),
            story = row.optStringOrNull("story"),
            intro = intro,
            introPanels = introPanels,
            unlocked = row.optBoolean("unlocked", true),
        )
    }

    /** 스테이지 픽커가 쓰는 한 벌 — 서버가 준 단계 목록과 단계별 그림. */
    data class StageCatalog(
        val stages: List<CallStage>,
        val artwork: Map<Int, StageArtwork>,
        /** 같은 응답의 관계 단계(`stage`). 여자친구 바로 걸기가 고르기를 건너뛸지 판단한다. */
        val relationshipStage: Int = 0,
        /**
         * 같은 응답의 `call_locales` — 이 캐릭터와 통화할 수 있는 콘텐츠 언어(목소리와 대화 콘텐츠가
         * 둘 다 있는 언어). null 이면 언어로 막지 않는다(구버전 서버). [callLanguageBlockOf] 가 읽는다.
         */
        val callLocales: List<String>? = null,
    )

    /**
     * 통화 단계 카탈로그. iOS `CallStageCatalog(validating:)` 와 같은 규칙이다.
     *
     * 이름과 잠금 여부를 **서버가 준다.** 앱이 이름 배열을 들고 있으면 항목이 3개뿐이라
     * 특전(보너스) 단계는 표시할 이름이 없다. `cleared` 는 관계 단계(`stage`)보다 낮거나
     * 같은 관계 단계 — 관계는 되돌아가지 않으므로 다시 고를 수 없다.
     */
    suspend fun fetchStageCatalog(characterId: String): StageCatalog? =
        withContext(Dispatchers.IO) {
            runApi("stage catalog") {
                val body = JSONObject(client.get("/api/v1/characters/$characterId", mapOf("locale" to contentLocaleFor(selectedUILocale()))))
                val rows = body.optJSONArray("stages") ?: return@runApi null
                val relationshipStage = body.optInt("stage", 0)
                com.dokilabs.android.data.RelationshipStages.record(characterId, relationshipStage)
                data class ParsedRow(val index: Int, val label: String, val isBonus: Boolean, val unlocked: Boolean, val art: StageArtwork)
                val parsed = (0 until rows.length()).mapNotNull { i ->
                    val row = rows.optJSONObject(i) ?: return@mapNotNull null
                    val index = row.optInt("index", 0)
                    if (index == 0) return@mapNotNull null
                    ParsedRow(
                        index = index,
                        label = row.optStringOrNull("label") ?: LocaleStore.text("스테이지 {n}", "Stage {n}").replace("{n}", index.toString()),
                        isBonus = row.optString("kind") == "bonus",
                        unlocked = row.optBoolean("unlocked", true),
                        art = parseStageArtwork(row),
                    )
                }.sortedBy { it.index }
                if (parsed.isEmpty()) return@runApi null
                recordStageLabels(characterId, rows)
                var previousRelationshipName: String? = null
                val stages = parsed.map { row ->
                    val stage = CallStage(
                        index = row.index,
                        title = row.label,
                        subtitle = "",
                        locked = !row.unlocked,
                        cleared = !row.isBonus && row.index <= relationshipStage,
                        previousName = previousRelationshipName,
                    )
                    if (!row.isBonus) previousRelationshipName = row.label
                    stage
                }
                // 키가 없거나 null 이면 null 로 둔다 — 빈 목록(어느 언어로도 못 건다)과 다르다.
                val callLocales = if (body.has("call_locales") && !body.isNull("call_locales")) {
                    body.optJSONArray("call_locales")?.let { list ->
                        (0 until list.length()).mapNotNull { (list.opt(it) as? String)?.trim()?.takeIf(String::isNotEmpty) }
                    }
                } else {
                    null
                }
                StageCatalog(stages, parsed.associate { it.index to it.art }, relationshipStage, callLocales)
            }
        }

    /**
     * 통화 중 고를 수 있는 행동. iOS `CallActionAPI.fetch` 와 같은 창구다.
     *
     * `GET /api/v1/characters/{id}/special-clips?stage=N` — 단계마다 다른 세트가 온다.
     * 등록이 없는 조합도 있다(`count: 0`). 그때는 빈 목록이고 화면이 안내를 대신 띄운다.
     */
    suspend fun fetchCallActions(characterId: String, stage: Int?): List<CallActionItem> =
        fetchCallActionList(characterId, stage).items

    /**
     * [fetchCallActions] 에 목록 전체의 잠금(`girlfriend`·`locked_reason`)까지 붙여 준다.
     * 여자친구 전이면 서버가 `locked_reason: "girlfriend_required"` 로 시트 전체를 잠근다.
     * 두 값이 없는 구버전 서버는 예전 동작 그대로(잠금 없음)다.
     */
    suspend fun fetchCallActionList(characterId: String, stage: Int?): CallActionList =
        withContext(Dispatchers.IO) {
            ensureGuestSession()
            runApi("call action list") {
                val body = client.get(
                    "/api/v1/characters/$characterId/special-clips",
                    mapOf("stage" to stage?.toString()),
                )
                val root = JSONObject(body)
                val rows = root.optJSONArray("actions").orEmpty()
                val items = (0 until rows.length()).mapNotNull { index ->
                    val row = rows.optJSONObject(index) ?: return@mapNotNull null
                    if (!row.optBoolean("is_active", true)) return@mapNotNull null
                    val url = row.optStringOrNull("url")
                    val clipKey = row.optStringOrNull("clip_key")
                    CallActionItem(
                        id = row.optInt("id", index),
                        label = row.optString("label").ifBlank { LocaleStore.text("행동", "Actions") },
                        description = row.optStringOrNull("description").orEmpty(),
                        videoUrl = url,
                        clipKey = clipKey,
                        category = CallActionCategory.resolveId(
                            serverValue = row.optStringOrNull("action_category")
                                ?: row.optStringOrNull("category"),
                            clipKey = clipKey,
                            videoUrl = url,
                        ),
                        accessTier = row.optString("access_tier", "free"),
                        audienceRating = row.optString("audience_rating", "ALL"),
                        assetRef = row.optStringOrNull("asset_ref"),
                        locked = row.optBoolean("locked", false),
                        lockReason = row.optStringOrNull("lock_reason"),
                        owned = row.optBoolean("owned", false),
                        creditPrice = if (row.has("credit_price") && !row.isNull("credit_price")) row.optInt("credit_price") else null,
                    )
                }.filter { StorePolicy.allows(it) }
                CallActionList.parseMeta(root, items)
            } ?: CallActionList(emptyList())
        }

    /** 한 턴의 답변에 맞는 후속 영상을 고른다. 실패해도 통화 자체는 계속되어야 하므로 null. */
    suspend fun pickFollowupClip(
        characterId: String,
        replyText: String,
        userMessage: String,
        stage: Int?,
    ): FollowupClipPick? = withContext(Dispatchers.IO) {
        if (replyText.isBlank()) return@withContext null
        ensureGuestSession()
        runCatching {
            val payload = JSONObject()
                .put("reply_text", replyText)
                .put("user_message", userMessage)
            stage?.let { payload.put("stage", it) }
            val root = JSONObject(client.post(
                "/api/v1/characters/$characterId/followup-clip",
                payload.toString(),
                timeoutSeconds = 8,
            ))
            val clip = root.optJSONObject("clip") ?: return@runCatching null
            val url = clip.optString("url").trim()
            if (url.isEmpty()) null else FollowupClipPick(
                url,
                root.optString("kind", "emotion"),
                root.optStringOrNull("mood") ?: clip.optStringOrNull("mood"),
            )
        }.onFailure { Log.w(TAG, "followup clip 선택 실패", it) }.getOrNull()
    }

    /** 유료 특별행동 한 편을 크레딧으로 영구 해금한다. */
    suspend fun purchaseCallAction(characterId: String, action: CallActionItem): CallActionItem =
        withContext(Dispatchers.IO) {
            ensureGuestSession()
            val assetRef = requireNotNull(action.assetRef) { LocaleStore.text("특별행동 구매 정보가 없습니다.", "No purchase details for this special action.") }
            val price = requireNotNull(action.creditPrice) { LocaleStore.text("특별행동 가격 정보가 없습니다.", "No price is set for this special action.") }
            val encodedRef = URLEncoder.encode(assetRef, Charsets.UTF_8.name())
            val response = client.post(
                "/api/v1/characters/$characterId/special-clips/$encodedRef/purchase",
                JSONObject().put("expected_credit_price", price).toString(),
                headers = mapOf("Idempotency-Key" to UUID.randomUUID().toString()),
            )
            val url = JSONObject(response).getString("url")
            action.copy(videoUrl = url, locked = false, lockReason = null, owned = true)
        }

    /**
     * 채팅 사진 한 장을 크레딧으로 연다(`POST /characters/{id}/photos/{photo_id}/unlock`).
     * 이미 연 사진이면 서버가 크레딧을 더 쓰지 않고 그대로 돌려준다. 성공하면 원본 주소(없으면 null).
     * 실패는 `IOException("HTTP 402: …")` 그대로 던진다 — 화면이 [com.dokilabs.android.data.purchaseFailureOf] 로 읽는다.
     */
    suspend fun unlockChatPhoto(characterId: String, request: ChatPhotoUnlockRequest): String? =
        withContext(Dispatchers.IO) {
            ensureGuestSession()
            val response = client.post(
                "/api/v1/characters/$characterId/photos/${request.photoId}/unlock",
                JSONObject().put("expected_credit_price", request.price).toString(),
                headers = mapOf("Idempotency-Key" to request.idempotencyKey),
            )
            JSONObject(response).optString("url").takeIf { it.isNotBlank() && it != "null" }
        }

    /**
     * 통화에 들어가면 캐릭터가 **먼저** 거는 첫 마디. iOS `CallConnectingView` → `VideoCallView` 흐름.
     *
     * 서버는 SSE 로 문장을 하나씩 흘린다. 다 모아서 한 번에 띄우지 않고 오는 대로 넘기는
     * 이유는 첫 문장이 3~4초 만에 오는데 마지막까지 기다리면 10초가 넘어서다.
     *
     *   event: accepted      생성 시작
     *   event: draft_delta   {"draftId","seq","text"}   ← 초안 조각(통화 자막이 한 글자씩 흘린다)
     *   event: draft_reset   초안 버리기
     *   event: sentence      {"text": "안녕하세요."}   ← 초안을 안 그리는 곳(채팅방)이 쓴다
     *   event: output_ready  전체 묶음(정본)
     *
     * `ttsClientId` 를 실으면 문장을 만드는 동시에 그 회선으로 목소리가 나간다.
     * 실패하면 조용히 접는다 — 첫 마디가 없어도 사용자가 먼저 말을 걸면 통화는 돌아간다.
     *
     * @param onDraftDelta 주면 초안을 흘려 받는다. 그러면 초안이 온 뒤의 sentence 는 오지 않는다.
     * @param onReplyReady 정본(output_ready)이 온 순간 전체 대사로 한 번 불린다.
     */
    suspend fun streamOpening(
        characterId: String,
        ttsClientId: String?,
        onDraftDelta: ((String) -> Unit)? = null,
        onDraftReset: () -> Unit = {},
        onReplyReady: (String) -> Unit = {},
        /** 여자친구 통화의 이용권이 끝났고 크레딧도 없어 서버가 402 로 막았다. */
        onCreditShort: () -> Unit = {},
        /** 이미 대화가 오간 run 이라 서버가 첫 마디를 막았다(409). 화면은 서버 전사로 되살린다. */
        onAlreadyPlayed: () -> Unit = {},
        onSentence: (String) -> Unit,
    ): String? = withContext(Dispatchers.IO) {
        ensureGuestSession()
        val payload = JSONObject()
        if (!ttsClientId.isNullOrBlank()) payload.put("tts_client_id", ttsClientId)
        var turnId: String? = null
        val progress = ConversationStreamProgress(useDrafts = onDraftDelta != null)
        var replyDelivered = false
        runCatching {
            client.stream(
                "/api/v1/conversations/$characterId/opening:stream",
                payload.toString(),
                onOpen = { turnId = it },
            ) { event, data ->
                dispatchStreamUpdates(progress.acceptUpdates(event, data), onSentence, onDraftDelta, onDraftReset)
                if (progress.committed && !replyDelivered) {
                    replyDelivered = true
                    if (progress.reply.isNotBlank()) onReplyReady(progress.reply)
                }
            }
        }.onFailure {
            Log.w(TAG, "opening stream 실패", it)
            if (insufficientCreditFrom(it.message) != null) onCreditShort()
            else if (isOpeningAlreadyPlayed(it.message)) onAlreadyPlayed()
        }
        turnId.takeIf { progress.committed }
    }

    private fun dispatchStreamUpdates(
        updates: List<ConversationStreamUpdate>,
        onSentence: (String) -> Unit,
        onDraftDelta: ((String) -> Unit)?,
        onDraftReset: () -> Unit,
    ) {
        for (update in updates) when (update) {
            is ConversationStreamUpdate.Sentence -> onSentence(update.text)
            is ConversationStreamUpdate.DraftDelta -> onDraftDelta?.invoke(update.text)
            ConversationStreamUpdate.DraftReset -> onDraftReset()
        }
    }

    /**
     * 대화 한 턴을 SSE 로 받는다. iOS `ConversationTurnStream` 과 같은 창구
     * (`POST /conversations/{id}/messages:stream` — 프레임 형식은 오프닝과 같다).
     *
     * 문장이 오는 대로 하나씩 말풍선에 얹는다 — 다 모아서 한 번에 띄우면 첫 문장이
     * 3초 만에 왔는데도 끝까지 기다리게 된다.
     *
     * Connection, committed output and failure are separate. After acceptance, recovery uses
     * the existing turn's event GET, never another message POST.
     *
     * 턴은 대답이 확정(output_ready)되면 끝난다(웹 `useCallTurn` 과 같다). 호감도 칩
     * (assessment_ready)은 기다리지 않는다 — 칩을 내지 않는 run(게이트 없는 옛 계약)이나
     * 평가가 늦는 경우에도 다음 말을 막지 않아야 한다. 호감도는 화면이 통화 정보로 따로 읽는다.
     */
    suspend fun streamChatTurn(
        characterId: String,
        message: String,
        ttsClientId: String? = null,
        /** 이번 턴의 카메라 관찰(관찰 계약 v1 JSON). 카메라가 꺼져 있으면 null — 싣지 않는다. */
        observation: String? = null,
        /** 이 발화 전에 캐릭터가 먼저 건넨 한마디의 서명 토큰(`/calls/{id}/reaction`). 다음 답이 그 말을 안다. */
        asides: List<String> = emptyList(),
        /**
         * 대답이 확정된 순간(output_ready) 전체 대답으로 한 번 불린다. 감정 영상 선택을 여기서
         * 바로 보낸다. iOS·웹도 같은 시점에 보낸다.
         */
        onReplyReady: (String) -> Unit = {},
        /**
         * 주면 초안(`draft_delta`)을 흘려 받는다 — 통화 자막이 한 글자씩 흘리는 재료다. 그러면
         * 초안이 온 뒤의 sentence 는 [onSentence] 로 오지 않는다(같은 글이 두 번 그려진다).
         */
        onDraftDelta: ((String) -> Unit)? = null,
        /** 그리던 초안이 무효가 됐다(`draft_reset`·실패·순서 깨짐). 화면은 초안을 지운다. */
        onDraftReset: () -> Unit = {},
        /** 서버가 턴을 접수했다(`accepted`). 끼어들며 껐던 받는 소리를 여기서 다시 켠다(iOS·웹과 같다). */
        onAccepted: () -> Unit = {},
        onSentence: (String) -> Unit,
    ): ConversationStreamResult = withContext(Dispatchers.IO) {
        val progress = ConversationStreamProgress(useDrafts = onDraftDelta != null)
        var streamOpened = false
        var turnId: String? = null
        var lastEventId: String? = null
        var replyDelivered = false
        var acceptedDelivered = false
        var creditShort: CreditShortfall? = null
        var needsCallConsent = false
        val handleEvent: (String, String) -> Unit = { event, data ->
            if (event == "accepted" && !acceptedDelivered) {
                acceptedDelivered = true
                onAccepted()
            }
            dispatchStreamUpdates(progress.acceptUpdates(event, data), onSentence, onDraftDelta, onDraftReset)
            if (progress.committed && !replyDelivered) {
                replyDelivered = true
                if (progress.reply.isNotBlank()) onReplyReady(progress.reply)
            }
        }
        val settled = { progress.terminalFailure || progress.committed }
        try {
            ensureGuestSession()
            val payload = JSONObject()
                .put("message", message)
                .put("client_message_id", UUID.randomUUID().toString())
            if (!ttsClientId.isNullOrBlank()) payload.put("tts_client_id", ttsClientId)
            // 관찰은 덤이다. 모양이 이상해도 턴은 그대로 보낸다(서버도 같은 규칙으로 버린다).
            observation?.let { raw -> runCatching { JSONObject(raw) }.getOrNull()?.let { payload.put("observation", it) } }
            if (asides.isNotEmpty()) payload.put("asides", JSONArray(asides.take(3)))
            // 디버그 빌드에서만 실은 관찰을 남긴다(열쇠와 시간뿐이다). QA 가 카메라 관찰이 실리는지 본다.
            if (com.dokilabs.android.BuildConfig.DEBUG) Log.d(TAG, "turn observation=${payload.opt("observation")}")
            client.stream(
                "/api/v1/conversations/$characterId/messages:stream", payload.toString(),
                onOpen = { streamOpened = true; turnId = it },
                onEventID = { lastEventId = it },
                stopWhen = settled,
                onEvent = handleEvent,
            )
        } catch (cancelled: kotlinx.coroutines.CancellationException) {
            throw cancelled
        } catch (error: Exception) {
            // 실패는 이 턴의 실패로 돌려준다. 같은 말을 다시 보내지 않는다 — 두 번째 생성 요청이 된다.
            creditShort = if (streamOpened) null else insufficientCreditFrom(error.message)
            needsCallConsent = !streamOpened && callCreditConsentFrom(error.message) != null
            Log.w(TAG, "chat turn stream failed; opened=$streamOpened", error)
        }
        val settledTurnId = turnId
        if (streamOpened && !settledTurnId.isNullOrBlank()) {
            repeat(3) {
                if (settled()) return@repeat
                kotlinx.coroutines.currentCoroutineContext().ensureActive()
                delay(2_000)
                try {
                    client.streamGet(
                        "/api/v1/conversations/$characterId/turns/$settledTurnId/events",
                        lastEventId = lastEventId, onEventID = { lastEventId = it },
                        stopWhen = settled,
                        onEvent = handleEvent,
                    )
                } catch (cancelled: kotlinx.coroutines.CancellationException) {
                    throw cancelled
                } catch (error: Exception) {
                    Log.w(TAG, "same-turn event recovery failed", error)
                }
            }
        }
        progress.result(streamOpened, turnId).let { result ->
            if (needsCallConsent) return@let result.copy(terminalFailure = true, failureCode = "CALL_CREDIT_CONSENT_REQUIRED")
            // 접수 전에 막혔다 — 다시 시도로는 안 풀리는 실패다(충전해야 한다).
            creditShort?.let { shortfall ->
                result.copy(creditShort = true, creditShortfall = shortfall, terminalFailure = true, failureCode = INSUFFICIENT_CREDIT_CODE)
            } ?: result
        }
    }

    /**
     * User-triggered recovery only reads the existing turn; it never posts the message again.
     * 대답이 확정되거나 실패로 끝나면 바로 닫는다 — 서버는 끝난 턴의 재조회를 열어 둘 수 있다.
     */
    suspend fun recoverChatTurn(
        characterId: String,
        turnId: String,
    ): ConversationStreamResult = withContext(Dispatchers.IO) {
        val progress = ConversationStreamProgress()
        try {
            client.streamGet(
                "/api/v1/conversations/$characterId/turns/$turnId/events",
                stopWhen = { progress.terminalFailure || progress.committed },
            ) { event, data -> progress.accept(event, data) }
        } catch (cancelled: kotlinx.coroutines.CancellationException) {
            throw cancelled
        } catch (error: Exception) {
            Log.w(TAG, "same-turn status check failed", error)
        }
        progress.result(true, turnId)
    }

    /**
     * 확정 턴의 추천 답변을 최대 3초 기다린다. POST는 한 번뿐이고 이후에는 GET으로만
     * 확인한다. 실패·구버전 서버는 빈 목록으로 낮춰 대화 자체를 막지 않는다.
     *
     * 요청마다 **3초 예산에서 남은 시간**을 제한으로 준다(iOS·웹과 같다). 예전에는 요청마다
     * 1초로 잘라서, 생성 직후 POST 가 1초를 넘기면 매번 실패해 추천이 거의 뜨지 않았다.
     * 실패는 삼키되 로그는 남긴다 — 조용히 비면 서버 문제인지 앱 문제인지 알 길이 없다.
     */
    suspend fun loadReplySuggestions(characterId: String, turnId: String): List<ReplySuggestionItem> =
        withContext(Dispatchers.IO) {
            ensureGuestSession()
            val path = "/api/v1/conversations/$characterId/turns/$turnId/reply-suggestions"
            val deadline = System.nanoTime() + 3_000_000_000L
            fun remainingMs() = (deadline - System.nanoTime()) / 1_000_000
            var response = runCatching { client.post(path, "{}", timeoutMillis = remainingMs()) }
                .onFailure { Log.w("doki.replies", "추천 답변 요청 실패: ${it.javaClass.simpleName}") }
                .getOrNull()
            var firstPoll = true
            var retryAfterMs = 0L

            while (System.nanoTime() < deadline) {
                val responseBody = response
                if (responseBody != null) {
                    val root = runCatching { JSONObject(responseBody) }.getOrNull() ?: run {
                        Log.w("doki.replies", "추천 답변 응답을 읽지 못했습니다")
                        return@withContext emptyList()
                    }
                    if (root.optString("turnId") != turnId) return@withContext emptyList()
                    when (root.optString("status")) {
                        "ready" -> {
                            val rows = root.optJSONArray("suggestions") ?: return@withContext emptyList()
                            val items = (0 until rows.length()).mapNotNull { index ->
                                val row = rows.optJSONObject(index) ?: return@mapNotNull null
                                val id = row.optString("id").trim()
                                val text = row.optString("text").trim()
                                if (id.isEmpty() || text.isEmpty()) null else ReplySuggestionItem(id, text)
                            }
                            return@withContext items.take(3).takeIf { it.size == 3 }.orEmpty()
                        }
                        "generating" -> retryAfterMs = root.optLong("retryAfterMs", 0).coerceAtLeast(0)
                        else -> return@withContext emptyList()
                    }
                }

                val waitMs = remainingMs()
                if (waitMs <= 0) break
                val baseDelay = if (firstPoll) 250L else 500L
                delay(minOf(maxOf(baseDelay, retryAfterMs), waitMs))
                firstPoll = false
                retryAfterMs = 0
                val budgetMs = remainingMs()
                if (budgetMs <= 0) break
                response = runCatching { client.get(path, timeoutMillis = budgetMs) }
                    .onFailure { Log.w("doki.replies", "추천 답변 확인 실패: ${it.javaClass.simpleName}") }
                    .getOrNull()
            }
            emptyList()
        }

    /** 마지막 숏츠 응답이 게스트라서 잘린 것인지. `loadMoreShorts` 뒤에도 최신값이다. */
    fun shortsWereGuestLimited(): Boolean = shortsGuestLimited

    private fun fetchShorts(
        characters: List<DokiCharacter>,
        characterId: String? = null,
        limit: Int = 12,
        cursor: String? = null,
    ): List<ShortItem> {
        val body = client.get(
            DokiEndpoints.SHORTS,
            mapOf("limit" to limit.toString(), "character_id" to characterId, "cursor" to cursor, "locale" to contentLocaleFor(selectedUILocale())),
        )
        val page = JSONObject(body)
        // 캐릭터별 목록(프로필 화면)은 전체 피드의 커서와 다른 흐름이라 섞지 않는다.
        if (characterId == null) {
            shortsCursor = page.optStringOrNull("next_cursor")
            shortsHasMore = shortsCursor != null
            shortsGuestLimited = page.optBoolean("guest_limited", false)
        }
        val shorts = page.optJSONArray("shorts").orEmpty()
        return (0 until shorts.length()).mapNotNull { index ->
            val row = shorts.optJSONObject(index) ?: return@mapNotNull null
            val characterId = row.optInt("character_id", 0).toString()
            val character = characters.firstOrNull { it.id == characterId }
                ?: row.toCharacter(index)
            row.toShortItem(index, character)
        }.filter { StorePolicy.allows(it) }.also {
            Log.i(TAG, "shorts loaded count=${it.size} hasMore=$shortsHasMore")
        }
    }

    /**
     * 통화 탭이 직접 부르는 대화 목록. iOS `ConversationAPI.list()` 와 같은 창구다.
     *
     * 홈을 받을 때 함께 받은 목록은 탭에 들어온 시점에 이미 낡았을 수 있다(방금 단계를
     * 올렸거나 새로 통화했다). iOS 는 탭이 뜰 때마다·당겨서 새로 고칠 때마다 다시 받는다.
     * 실패하면 null — 화면이 "없다"와 "못 받았다"를 나눠 말한다.
     */
    suspend fun loadConversations(characters: List<DokiCharacter>): List<ChatRow>? = withContext(Dispatchers.IO) {
        runApi("conversations") {
            ensureGuestSession()
            fetchConversations(characters)
        }
    }

    suspend fun roomPreferences(characterId: String): RoomPreferences = withContext(Dispatchers.IO) {
        ensureGuestSession()
        val row = JSONObject(client.get("/api/v1/conversations/$characterId/preferences"))
        RoomPreferences(row.getBoolean("is_pinned"), row.getBoolean("notifications_muted"))
    }

    suspend fun updateRoomPreferences(
        characterId: String,
        isPinned: Boolean? = null,
        notificationsMuted: Boolean? = null,
    ): RoomPreferences = withContext(Dispatchers.IO) {
        ensureGuestSession()
        val body = JSONObject()
        isPinned?.let { body.put("is_pinned", it) }
        notificationsMuted?.let { body.put("notifications_muted", it) }
        val row = JSONObject(client.patch("/api/v1/conversations/$characterId/preferences", body.toString()))
        RoomPreferences(row.getBoolean("is_pinned"), row.getBoolean("notifications_muted"))
    }

    suspend fun leaveRoom(characterId: String) = withContext(Dispatchers.IO) {
        ensureGuestSession()
        client.post("/api/v1/conversations/$characterId/leave")
    }

    private fun fetchConversations(characters: List<DokiCharacter>): List<ChatRow> {
        val body = client.get(DokiEndpoints.CONVERSATIONS, mapOf("locale" to contentLocaleFor(selectedUILocale())))
        val rows = JSONObject(body).optJSONArray("conversations").orEmpty()
        return (0 until rows.length()).mapNotNull { index ->
            val row = rows.optJSONObject(index) ?: return@mapNotNull null
            val characterId = row.optInt("character_id", 0).toString()
            val rowStage = if (row.has("stage") && !row.isNull("stage")) row.optInt("stage") else null
            com.dokilabs.android.data.RelationshipStages.record(characterId, rowStage)
            val known = characters.firstOrNull { it.id == characterId }
            // 관계 단계는 이 응답이 정본이다(회원·캐릭터 쌍). 탐색 목록에서 가져온 캐릭터는
            // 단계가 비어 있거나 낡았을 수 있어 덮어쓴다 — 단 내려가지는 않는다(iOS
            // `RelationshipStage.apply` 와 같다. 낮은 값은 '내 응답이 아니다'라는 뜻이다).
            val character = known?.let {
                it.copy(
                    stage = listOfNotNull(it.stage, rowStage).maxOrNull(),
                    imageUrl = it.imageUrl ?: row.optStringOrNull("profile_photo_url"),
                )
            } ?: row.toCharacter(index)
            ChatRow(
                id = row.optInt("character_id", index),
                character = character,
                // 미리보기가 없으면 비워 둔다. 무엇으로 채울지는 화면이 정한다(iOS 는 행마다 다르다).
                preview = row.optStringOrNull("preview").orEmpty(),
                time = LocaleStore.text("최근", "Recent"),
                urgent = row.optBoolean("urgent", false),
            )
        }.also {
            Log.i(TAG, "conversations loaded count=${it.size}")
        }
    }

    private fun fetchFollowing(): List<DokiCharacter> {
        val body = client.get("/api/v1/members/me/following", mapOf("locale" to contentLocaleFor(selectedUILocale())))
        val rows = JSONObject(body).optJSONArray("characters").orEmpty()
        return (0 until rows.length()).mapNotNull { index ->
            rows.optJSONObject(index)?.toCharacter(index)?.copy(isFollowing = true)
        }.also {
            Log.i(TAG, "following loaded count=${it.size}")
        }
    }

    private fun fetchLikedShorts(): List<LikedShort> {
        val rows = JSONObject(client.get("/api/v1/members/me/likes/shorts", mapOf("locale" to contentLocaleFor(selectedUILocale()))))
            .optJSONArray("items").orEmpty()
        return (0 until rows.length()).mapNotNull { index ->
            val row = rows.optJSONObject(index) ?: return@mapNotNull null
            LikedShort(
                id = row.optInt("id", index),
                characterId = row.optInt("character_id", 0).toString(),
                characterName = row.optStringOrNull("character_name").orEmpty(),
                caption = row.optStringOrNull("caption").orEmpty(),
                thumbnailUrl = row.optStringOrNull("thumb_url"),
            )
        }.also {
            Log.i(TAG, "liked shorts loaded count=${it.size}")
        }
    }

    private fun fetchLikedGallery(): List<LikedGalleryMedia> {
        val rows = JSONObject(client.get("/api/v1/members/me/likes/gallery", mapOf("locale" to contentLocaleFor(selectedUILocale()))))
            .optJSONArray("items").orEmpty()
        return (0 until rows.length()).mapNotNull { index ->
            val row = rows.optJSONObject(index) ?: return@mapNotNull null
            LikedGalleryMedia(
                id = "${row.optInt("gallery_id", index)}-${row.optStringOrNull("url").orEmpty()}",
                galleryId = row.optInt("gallery_id", index),
                characterId = row.optInt("character_id", 0).toString(),
                isVideo = row.optBoolean("is_video", false),
                thumbnailUrl = row.optStringOrNull("thumb_url"),
                fullUrl = row.optStringOrNull("url"),
            )
        }.also {
            Log.i(TAG, "liked gallery loaded count=${it.size}")
        }
    }

    private fun fetchCharacterProfile(characterId: String): DokiCharacter {
        val body = try {
            JSONObject(client.get("/api/v1/characters/$characterId", mapOf("locale" to contentLocaleFor(selectedUILocale()))))
        } catch (failure: java.io.IOException) {
            // 본인인증 잠금(403)이면 안내 시트를 띄운다. 목록이 잠금을 몰랐던 경우(캐시·딥링크)의 안전망이다.
            ContentLock.promptFromFailure(failure.message, LockSubject.Character, characterId)
            throw failure
        }
        body.optJSONArray("stages")?.let { recordStageLabels(characterId, it) }
        return body.toCharacter(0)
    }

    /**
     * 캐릭터 상세의 관계 단계 이름을 [StageLabels] 에 적어 둔다. 통화 탭 상태말·다음 단계 계산이
     * 앱에 박힌 이름 대신 이것을 쓴다. 특전(bonus) 단계와 이름이 빈 단계는 적지 않는다.
     */
    private fun recordStageLabels(characterId: String, rows: JSONArray) {
        val labels = (0 until rows.length()).mapNotNull { i ->
            val row = rows.optJSONObject(i) ?: return@mapNotNull null
            val index = row.optInt("index", 0)
            if (index <= 0 || row.optString("kind") == "bonus") return@mapNotNull null
            row.optStringOrNull("label")?.let { index to it }
        }.toMap()
        StageLabels.record(characterId, labels)
    }

    private fun fetchGallery(characterId: String, characterName: String): List<DokiPost> {
        val rows = JSONObject(
            client.get(
                "/api/v1/characters/$characterId/gallery",
                mapOf("limit" to "30"),
            ),
        ).optJSONArray("items").orEmpty()
        return (0 until rows.length()).mapNotNull { index ->
            val row = rows.optJSONObject(index) ?: return@mapNotNull null
            val mediaUrls = row.optStringArray("media_urls")
            val mediaTypes = row.optStringArray("media_types")
            val thumbUrls = row.optStringArray("thumb_urls")
            val fullUrl = mediaUrls.firstOrNull()
            val thumbUrl = thumbUrls.firstOrNull() ?: fullUrl
            val type = mediaTypes.firstOrNull().orEmpty()
            // 미디어 전부. 종류가 빠진 자리는 이미지로 본다(iOS `GalleryPost.items`).
            val media = mediaUrls.mapIndexedNotNull { offset, url ->
                url.takeIf { it.isNotBlank() }?.let { PostMedia(it, mediaTypes.getOrNull(offset) == "video") }
            }
            DokiPost(
                id = row.optInt("id", index),
                characterId = characterId,
                characterName = row.optStringOrNull("character_name") ?: characterName,
                time = LocaleStore.text("최근", "Recent"),
                text = row.optStringOrNull("caption"),
                likes = row.optInt("like_count", 0),
                liked = row.optBoolean("liked", false),
                imageUrl = thumbUrl,
                fullUrl = fullUrl,
                isVideo = type == "video" || fullUrl?.isVideoUrl() == true,
                isGirlfriendOnly = row.optStringOrNull("visibility") == "girlfriend",
                createdAt = row.optStringOrNull("created_at"),
                media = media,
                paid = row.paidFields(),
                audienceRating = row.optStringOrNull("audience_rating") ?: "ALL",
                lockReason = ContentLock.normalize(row.optStringOrNull("lock_reason")),
            )
        }.filter { StorePolicy.allows(it) }
    }

    private fun JSONObject.optIntOrNull(name: String): Int? =
        if (has(name) && !isNull(name)) optInt(name) else null

    /** 서버 유료 필드. 구버전 응답은 키가 없어 무료로 읽힌다. */
    private fun JSONObject.paidFields(): PaidFields = PaidFields(
        isPaid = optBoolean("is_paid", false),
        locked = optBoolean("locked", false),
        productId = optIntOrNull("product_id"),
        priceVersion = optIntOrNull("price_version"),
        unlockCost = optIntOrNull("unlock_cost"),
    )

    private fun JSONObject.toShortItem(index: Int, character: DokiCharacter): ShortItem = ShortItem(
        id = optInt("id", index),
        character = character,
        caption = optStringOrNull("caption").orEmpty(),
        sound = optStringOrNull("sound") ?: "dokilabs",
        likes = optInt("like_count", 0),
        comments = optInt("comment_count", 0),
        // 잠긴 편이면 서버가 흐린 사본을 준다. 원본 썸네일로 떨어지지 않는다.
        thumbnailUrl = optStringOrNull("thumbnail_url"),
        videoUrl = bestVariantUrl() ?: optStringOrNull("video_url"),
        liked = optBoolean("liked", false),
        isPhoto = optStringOrNull("media_type") == "image",
        paid = paidFields(),
        audienceRating = optStringOrNull("audience_rating") ?: "ALL",
        lockReason = ContentLock.normalize(optStringOrNull("lock_reason")),
        width = optIntOrNull("width")?.takeIf { it > 0 },
        height = optIntOrNull("height")?.takeIf { it > 0 },
    )

    private inline fun <T> runApi(label: String, block: () -> T): T? =
        try {
            block()
        } catch (t: Throwable) {
            Log.w(TAG, "$label API failed: ${t.message}", t)
            null
        }

    private fun JSONObject.toCharacter(index: Int): DokiCharacter {
        val idValue = if (has("id")) optInt("id") else optInt("character_id", index)
        return DokiCharacter(
            id = idValue.toString(),
            name = optStringOrNull("name")
                ?: optStringOrNull("character_name")
                ?: LocaleStore.text("캐릭터 {n}", "Character {n}").replace("{n}", (index + 1).toString()),
            handle = optStringOrNull("handle") ?: "",
            description = optStringOrNull("description")
                ?: optStringOrNull("preview")
                ?: "",
            followers = "",
            posts = 0,
            online = false,
            hue = 0.56f + (index % 3) * 0.1f,
            imageUrl = optStringOrNull("profile_photo_url"),
            videoUrl = bestVariantUrl() ?: optStringOrNull("profile_video_url"),
            stage = if (has("stage") && !isNull("stage")) optInt("stage") else null,
            age = optStringOrNull("age"),
            job = optStringOrNull("job"),
            tags = optJSONArray("tags")?.let { tags ->
                (0 until tags.length()).mapNotNull { tags.optString(it).takeIf(String::isNotBlank) }
            }.orEmpty().ifEmpty { hobbyTags(optStringOrNull("hobby")) },
            isFollowing = optBoolean("is_following", false),
            callEnabled = optBoolean("call_enabled", true),
            profileCard = parseProfileCard(this),
            locked = optBoolean("locked", false),
            lockReason = ContentLock.normalize(optStringOrNull("lock_reason")),
            partner = parseCharacterPartner(this),
        ).also { com.dokilabs.android.data.RelationshipStages.record(it.id, it.stage) }
    }

    private fun JSONObject.bestVariantUrl(): String? {
        val variants = optJSONObject("variants") ?: return null
        return variants.optStringOrNull("standard")
            ?: variants.optStringOrNull("hq")
            ?: variants.optStringOrNull("original")
    }

    private fun JSONArray?.orEmpty(): JSONArray = this ?: JSONArray()

    /**
     * 서버 tags 가 비었을 때 취미 문장에서 태그를 뽑는다.
     *
     * 형태소 분석기가 아니라서 틀릴 수 있지만, 서버 tags 가 채워질 때까지의 자리채움이다.
     * iOS `ExploreCharacter.displayTags` 와 같은 규칙을 쓴다 — 두 화면에 다른 태그가
     * 뜨면 같은 캐릭터로 안 보인다.
     */
    private fun hobbyTags(hobby: String?): List<String> {
        if (hobby.isNullOrBlank()) return emptyList()
        return hobby.split(",").mapNotNull { keyword(it) }.take(4)
    }

    private fun keyword(phrase: String): String? {
        val particles = listOf("으로", "에서", "이랑", "하고", "로", "랑", "와", "과", "의", "에")
        val words = phrase.trim().split(" ").filter { it.isNotBlank() }
        val stripped = words.map { word ->
            particles.firstOrNull { word.endsWith(it) && word.length > it.length + 1 }
                ?.let { word.dropLast(it.length) } ?: word
        }
        // '보러', '가기', '찍기' 같은 동사 어간은 태그감이 아니다. 명사가 대개 가장 길고
        // 앞쪽에 온다 — 같은 길이면 앞의 것을 고른다.
        val verbish = listOf("하기", "가기", "찍기", "쓰기", "보기", "타기", "듣기", "만들기", "보러", "먹기")
        val candidates = stripped.filter { w -> verbish.none { w.endsWith(it) } }
        return (candidates.ifEmpty { stripped }).maxByOrNull { it.length }?.takeIf { it.isNotBlank() }
    }

    private fun JSONObject.optStringOrNull(name: String): String? =
        optString(name).takeIf { it.isNotBlank() && it != "null" }

    private fun JSONObject.optStringArray(name: String): List<String> {
        val array = optJSONArray(name) ?: return emptyList()
        return (0 until array.length()).mapNotNull {
            array.optString(it).takeIf { value -> value.isNotBlank() && value != "null" }
        }
    }

    private fun mergeCharacter(base: DokiCharacter, detail: DokiCharacter): DokiCharacter =
        base.copy(
            name = detail.name.takeIf { it.isNotBlank() } ?: base.name,
            handle = detail.handle.takeIf { it.isNotBlank() } ?: base.handle,
            description = detail.description.takeIf { it.isNotBlank() } ?: base.description,
            imageUrl = detail.imageUrl ?: base.imageUrl,
            videoUrl = detail.videoUrl ?: base.videoUrl,
            stage = detail.stage ?: base.stage,
            age = detail.age ?: base.age,
            job = detail.job ?: base.job,
            tags = detail.tags.ifEmpty { base.tags },
            isFollowing = detail.isFollowing || base.isFollowing,
            profileCard = if (detail.profileCard.isEmpty) base.profileCard else detail.profileCard,
            // 상세와 목록은 같은 서버가 같은 규칙으로 준다. 상세가 더 새 값이다.
            partner = detail.partner,
        )

    private fun String.isVideoUrl(): Boolean {
        val path = substringBefore('?').lowercase()
        return path.endsWith(".mp4") || path.endsWith(".mov") || path.endsWith(".m4v") || path.endsWith(".webm")
    }

    private companion object {
        const val TAG = "DokiRepository"

        /** 한 턴이 7~12초다. 기본 20초로는 정상 응답이 잘린다(웹 SEND_MESSAGE_TIMEOUT_MS 와 같은 값). */
        const val SEND_MESSAGE_TIMEOUT_SECONDS = 60L

        /** 탐색을 끝없이 따라가지 않게 거는 상한(50명 × 10장). */
        const val EXPLORE_MAX_PAGES = 10
    }
}

/** `/call-clips` 응답을 세트로 읽는다. 순서는 서버가 준 그대로다. */
/**
 * 캐릭터 응답(목록·탐색·상세)의 관계 호칭 `partner`. 서버가 `gender` 를 정규화해 준다.
 * 칸이 없거나(구버전 서버) null·모르는 값이면 여자친구 — 예전 화면 그대로다.
 */
internal fun parseCharacterPartner(json: JSONObject): com.dokilabs.android.data.Partner =
    com.dokilabs.android.data.Partner.fromWire(if (json.isNull("partner")) null else json.optString("partner"))

internal fun parseCallClipSet(body: JSONObject): CallClipSet {
    fun rows(array: org.json.JSONArray?): List<Pair<String, String>> =
        (0 until (array?.length() ?: 0)).mapNotNull { i ->
            val row = array?.optJSONObject(i) ?: return@mapNotNull null
            val url = row.optString("url").trim().takeIf { it.isNotEmpty() && it != "null" } ?: return@mapNotNull null
            row.optString("clip_key") to url
        }
    val idle = body.optJSONObject("idle")
    val idleByMood = idle?.keys()?.asSequence()
        ?.associateWith { mood -> rows(idle.optJSONArray(mood)).map { it.second } }
        .orEmpty()
    return CallClipSet(
        stage = if (body.has("stage") && !body.isNull("stage")) body.optInt("stage") else null,
        idle = idleByMood,
        speaking = rows(body.optJSONArray("speaking")).map { it.second },
        reaction = rows(body.optJSONArray("reaction")),
        followup = rows(body.optJSONArray("followup")),
    )
}
