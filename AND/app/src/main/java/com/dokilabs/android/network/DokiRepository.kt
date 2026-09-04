package com.dokilabs.android.network

import android.util.Log
import com.dokilabs.android.data.ChatMessage
import com.dokilabs.android.data.ChatRow
import com.dokilabs.android.data.BlockedCharacter
import com.dokilabs.android.data.DokiCharacter
import com.dokilabs.android.data.DokiPost
import com.dokilabs.android.data.LikedGalleryMedia
import com.dokilabs.android.data.LikedShort
import com.dokilabs.android.data.MemberProfile
import com.dokilabs.android.data.NoticeItem
import com.dokilabs.android.data.ShortItem
import com.dokilabs.android.data.TermsDocument
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject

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
)

data class DokiProfileData(
    val character: DokiCharacter,
    val posts: List<DokiPost>,
    val shorts: List<ShortItem>,
)

object DokiSession {
    @Volatile
    var accessToken: String? = null
        private set

    /**
     * 지금 토큰이 회원 것인가(게스트가 아닌가).
     *
     * 토큰은 메모리에만 들고 있어서 앱을 껐다 켜면 사라진다. 그때 이 값도 false 로 돌아가고,
     * 화면이 그걸 보고 소셜 세션에서 다시 발급받는다.
     */
    var isMember: Boolean = false
        private set

    fun update(token: String?, member: Boolean = false) {
        accessToken = token?.takeIf { it.isNotBlank() }
        isMember = accessToken != null && member
    }
}

class DokiRepository(
    private val client: DokiApiClient = DokiApiClient(tokenProvider = { DokiSession.accessToken }),
) {
    suspend fun loadHome(): DokiHomeData = withContext(Dispatchers.IO) {
        var connected = false
        var error: String? = null

        try {
            ensureGuestSession()
            connected = true
        } catch (t: Throwable) {
            error = "게스트 로그인 실패: ${t.message}"
            Log.w(TAG, error, t)
        }

        val characters = runApi("explore", ::fetchExplore).also {
            connected = connected || it != null
        }.orEmpty()

        val posts = characters.mapIndexed { index, character ->
            DokiPost(
                id = character.id.toIntOrNull() ?: index,
                characterId = character.id,
                characterName = character.name,
                time = "방금",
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
        val messages = JSONObject(body).optJSONArray("messages").orEmpty()
        // 예전에는 응답을 무조건 뒤집었다(iOS 도 같은 실수를 했다). 서버는 오래된 순으로
        // 주므로 뒤집으면 대화방이 거꾸로 그려진다. 순서는 응답이 아니라 시각으로 정한다 —
        // created_at 은 UTC ISO-8601 이라 문자열 비교로도 시간 순서가 맞는다.
        val rows = (0 until messages.length()).mapNotNull { index ->
            val row = messages.optJSONObject(index) ?: return@mapNotNull null
            ChatMessage(
                id = row.optInt("id", index),
                fromMe = row.optString("role") in setOf("member", "user"),
                text = row.optString("content").ifBlank { return@mapNotNull null },
                createdAt = row.optString("created_at").ifBlank { null },
            )
        }
        // 시각이 하나라도 비어 오면(구버전 응답) 받은 순서를 그대로 둔다.
        if (rows.any { it.createdAt == null }) rows
        else rows.sortedWith(compareBy({ it.createdAt }, { it.id }))
    }

    suspend fun sendMessage(characterId: String, message: String): List<ChatMessage> =
        withContext(Dispatchers.IO) {
            ensureGuestSession()
            val response = client.post(
                "/api/v1/conversations/$characterId/messages",
                JSONObject().put("message", message).toString(),
            )
            val replies = JSONObject(response).optJSONArray("replies").orEmpty()
            val sent = ChatMessage(System.nanoTime().toInt(), true, message)
            val received = (0 until replies.length()).mapNotNull { index ->
                val row = replies.optJSONObject(index) ?: return@mapNotNull null
                ChatMessage(
                    id = row.optInt("message_id", index),
                    fromMe = false,
                    text = row.optString("reply").ifBlank { return@mapNotNull null },
                )
            }
            listOf(sent) + received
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
            )
        }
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
        )
    }

    suspend fun deleteAccount(): Boolean = withContext(Dispatchers.IO) {
        ensureGuestSession()
        runCatching { client.delete("/api/v1/members/me"); true }
            .getOrDefault(false)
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

    suspend fun loadTerms(): List<TermsDocument> = withContext(Dispatchers.IO) {
        runApi("terms") {
            val rows = JSONObject(client.get("/api/v1/terms")).optJSONArray("documents").orEmpty()
            (0 until rows.length()).mapNotNull { index ->
                val row = rows.optJSONObject(index) ?: return@mapNotNull null
                TermsDocument(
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

    suspend fun reportCharacter(characterId: Int, reason: String, detail: String): Boolean =
        reportContent("character", characterId, reason, detail)

    private suspend fun reportContent(
        targetType: String,
        targetId: Int,
        reason: String,
        detail: String,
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

    private suspend fun exchangeSocialToken(
        path: String,
        body: JSONObject,
        provider: String,
    ): Boolean = withContext(Dispatchers.IO) {
        runCatching {
            val response = JSONObject(client.post(path, body.toString()))
            val token = response.optString("access_token").takeIf { it.isNotBlank() }
                ?: return@runCatching false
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
        DokiSession.update(response.optString("access_token"))
        Log.i(TAG, "guest session ready")
    }

    private fun fetchExplore(): List<DokiCharacter> {
        val body = client.get(DokiEndpoints.EXPLORE, mapOf("limit" to "20"))
        val characters = JSONObject(body).optJSONArray("characters").orEmpty()
        return (0 until characters.length()).mapNotNull { index ->
            characters.optJSONObject(index)?.toCharacter(index)
        }.also {
            Log.i(TAG, "explore loaded count=${it.size}")
        }
    }

    /**
     * 다음 장을 가리키는 커서. null 이면 더 없다.
     *
     * 예전에는 12편을 한 번 받고 끝이었다. 서버에는 수십 편이 있는데 화면에는 늘 12칸만
     * 깔려서, 볼 것이 없는 앱처럼 보였다.
     */
    private var shortsCursor: String? = null
    private var shortsHasMore: Boolean = true

    /** 다음 장을 받아 온다. 더 없으면 빈 목록. 첫 장은 loadHome 이 받는다. */
    suspend fun loadMoreShorts(characters: List<DokiCharacter>): List<ShortItem> =
        withContext(Dispatchers.IO) {
            if (!shortsHasMore) return@withContext emptyList()
            runApi("shorts page") { fetchShorts(characters, cursor = shortsCursor) }.orEmpty()
        }

    private fun fetchShorts(
        characters: List<DokiCharacter>,
        characterId: String? = null,
        limit: Int = 12,
        cursor: String? = null,
    ): List<ShortItem> {
        val body = client.get(
            DokiEndpoints.SHORTS,
            mapOf("limit" to limit.toString(), "character_id" to characterId, "cursor" to cursor),
        )
        val page = JSONObject(body)
        // 캐릭터별 목록(프로필 화면)은 전체 피드의 커서와 다른 흐름이라 섞지 않는다.
        if (characterId == null) {
            shortsCursor = page.optStringOrNull("next_cursor")
            shortsHasMore = shortsCursor != null
        }
        val shorts = page.optJSONArray("shorts").orEmpty()
        return (0 until shorts.length()).mapNotNull { index ->
            val row = shorts.optJSONObject(index) ?: return@mapNotNull null
            val characterId = row.optInt("character_id", 0).toString()
            val character = characters.firstOrNull { it.id == characterId }
                ?: row.toCharacter(index)
            ShortItem(
                id = row.optInt("id", index),
                character = character,
                caption = row.optStringOrNull("caption").orEmpty(),
                sound = row.optStringOrNull("sound") ?: "dokilabs",
                likes = row.optInt("like_count", 0),
                comments = row.optInt("comment_count", 0),
                thumbnailUrl = row.optStringOrNull("thumbnail_url"),
                videoUrl = row.bestVariantUrl() ?: row.optStringOrNull("video_url"),
                liked = row.optBoolean("liked", false),
                isPhoto = row.optStringOrNull("media_type") == "image",
            )
        }.also {
            Log.i(TAG, "shorts loaded count=${it.size}")
        }
    }

    private fun fetchConversations(characters: List<DokiCharacter>): List<ChatRow> {
        val body = client.get(DokiEndpoints.CONVERSATIONS)
        val rows = JSONObject(body).optJSONArray("conversations").orEmpty()
        return (0 until rows.length()).mapNotNull { index ->
            val row = rows.optJSONObject(index) ?: return@mapNotNull null
            val characterId = row.optInt("character_id", 0).toString()
            val character = characters.firstOrNull { it.id == characterId }
                ?: row.toCharacter(index)
            ChatRow(
                id = row.optInt("character_id", index),
                character = character,
                preview = row.optString("preview").ifBlank { "대화를 시작해 보세요." },
                time = "최근",
                urgent = row.optBoolean("urgent", false),
            )
        }.also {
            Log.i(TAG, "conversations loaded count=${it.size}")
        }
    }

    private fun fetchFollowing(): List<DokiCharacter> {
        val body = client.get("/api/v1/members/me/following")
        val rows = JSONObject(body).optJSONArray("characters").orEmpty()
        return (0 until rows.length()).mapNotNull { index ->
            rows.optJSONObject(index)?.toCharacter(index)?.copy(isFollowing = true)
        }.also {
            Log.i(TAG, "following loaded count=${it.size}")
        }
    }

    private fun fetchLikedShorts(): List<LikedShort> {
        val rows = JSONObject(client.get("/api/v1/members/me/likes/shorts"))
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
        val rows = JSONObject(client.get("/api/v1/members/me/likes/gallery"))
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
        return JSONObject(client.get("/api/v1/characters/$characterId")).toCharacter(0)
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
            DokiPost(
                id = row.optInt("id", index),
                characterId = characterId,
                characterName = row.optStringOrNull("character_name") ?: characterName,
                time = "최근",
                text = row.optStringOrNull("caption"),
                likes = row.optInt("like_count", 0),
                liked = row.optBoolean("liked", false),
                imageUrl = thumbUrl,
                fullUrl = fullUrl,
                isVideo = type == "video" || fullUrl?.isVideoUrl() == true,
                isGirlfriendOnly = row.optStringOrNull("visibility") == "girlfriend",
                createdAt = row.optStringOrNull("created_at"),
            )
        }
    }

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
                ?: "캐릭터 ${index + 1}",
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
        )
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
        )

    private fun String.isVideoUrl(): Boolean {
        val path = substringBefore('?').lowercase()
        return path.endsWith(".mp4") || path.endsWith(".mov") || path.endsWith(".m4v") || path.endsWith(".webm")
    }

    private companion object {
        const val TAG = "DokiRepository"
    }
}
