package com.dokilabs.android.data

import android.content.Context
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import org.json.JSONArray
import org.json.JSONObject

/*
 * 서버가 내려주는 앱 설정(`GET /api/v1/app/config`).
 *
 * 숫자·문구를 앱에 박아 두면 바꿀 때마다 Play 심사를 다시 받아야 한다. 여기 모인 값은
 * 서버가 정본이고, **키가 없거나 읽을 수 없으면 오늘 앱에 박혀 있던 값으로 떨어진다** —
 * 서버가 아무것도 안 보내도 동작이 바뀌지 않게 하는 것이 이 파일의 계약이다.
 */

/** 통화 받아쓰기 판정 문턱(`voice.gate`). 시간은 초 단위로 들고 있는다([com.dokilabs.android.call.VoiceGate] 와 같은 단위). */
data class VoiceGateConfig(
    val openLevel: Double = 380.0,
    val openLevelWhileCharacterSpeaks: Double = 1800.0,
    val silenceToCloseSec: Double = 1.0,
    val minSpeechSec: Double = 0.20,
    val maxSpeechSec: Double = 45.0,
    val initialNoiseFloor: Double = 180.0,
) {
    companion object {
        val DEFAULT = VoiceGateConfig()

        /**
         * 필드마다 따로 읽는다. 하나가 틀려도(음수·문자열) 그 필드만 기본값으로 두고 나머지는 쓴다.
         * JSON 자체가 깨졌으면 전부 기본값.
         */
        fun parse(raw: String?): VoiceGateConfig {
            val json = raw?.trim()?.takeIf { it.isNotEmpty() }
                ?.let { runCatching { JSONObject(it) }.getOrNull() }
                ?: return DEFAULT
            fun positive(key: String): Double? =
                if (json.has(key) && !json.isNull(key)) json.optDouble(key).takeIf { it.isFinite() && it > 0 } else null
            return VoiceGateConfig(
                openLevel = positive("open_level") ?: DEFAULT.openLevel,
                openLevelWhileCharacterSpeaks = positive("open_level_speaking") ?: DEFAULT.openLevelWhileCharacterSpeaks,
                silenceToCloseSec = positive("silence_close_ms")?.div(1000.0) ?: DEFAULT.silenceToCloseSec,
                minSpeechSec = positive("min_speech_ms")?.div(1000.0) ?: DEFAULT.minSpeechSec,
                maxSpeechSec = positive("max_speech_ms")?.div(1000.0) ?: DEFAULT.maxSpeechSec,
                initialNoiseFloor = positive("noise_floor") ?: DEFAULT.initialNoiseFloor,
            )
        }
    }
}

/**
 * 특별 행동 탭 하나(`action.categories` 의 한 줄). 제목·설명은 언어별로 오고, 없는 언어는 ko 로 떨어진다.
 *
 * id 는 서버·웹·DB 가 주고받는 분류값(`aegyo`·`touch`·`allure`·`private`)이다. 화면에 보이는 낱말만 바뀐다.
 */
data class CallActionCategory(
    val id: String,
    val titles: Map<String, String>,
    val descriptions: Map<String, String>,
) {
    /** [language] 는 "ko"·"en"·"ja"·"hi"·"es" 같은 두 글자 언어 코드. 그 언어가 없으면 영어, 영어도 없으면 한국어. */
    fun title(language: String): String = pick(titles, language) ?: id
    fun description(language: String): String = pick(descriptions, language).orEmpty()

    private fun pick(values: Map<String, String>, language: String): String? =
        values[language]?.takeIf { it.isNotBlank() }
            ?: values["en"]?.takeIf { language != "ko" && it.isNotBlank() }
            ?: values["ko"]?.takeIf { it.isNotBlank() }

    companion object {
        /** 오늘 앱에 박혀 있던 네 구역. 서버 목록이 없거나 깨졌을 때 쓴다(2026-09-29 이름 그대로). */
        val DEFAULTS: List<CallActionCategory> = listOf(
            CallActionCategory(
                "aegyo",
                mapOf("ko" to "애교", "en" to "Cute", "ja" to "かわいい仕草", "hi" to "प्यारी अदा", "es" to "Ternura"),
                mapOf(
                    "ko" to "가볍고 귀여운 반응을 볼 수 있어요.", "en" to "Light, cute reactions.",
                    "ja" to "軽くてかわいい反応が見られます。", "hi" to "हल्की, प्यारी प्रतिक्रियाएँ।", "es" to "Reacciones ligeras y tiernas.",
                ),
            ),
            CallActionCategory(
                "touch",
                mapOf("ko" to "상호작용", "en" to "Interaction", "ja" to "インタラクション", "hi" to "इंटरैक्शन", "es" to "Interacción"),
                mapOf(
                    "ko" to "장난스럽게 다가오는 반응이에요.", "en" to "Playful reactions coming your way.",
                    "ja" to "いたずらっぽく近づく反応です。", "hi" to "शरारती अंदाज़ में पास आने वाली प्रतिक्रियाएँ।", "es" to "Reacciones traviesas que se acercan a ti.",
                ),
            ),
            CallActionCategory(
                "allure",
                mapOf("ko" to "매력", "en" to "Charm", "ja" to "魅力", "hi" to "आकर्षण", "es" to "Encanto"),
                mapOf(
                    "ko" to "카메라를 보며 짓는 포즈예요.", "en" to "Poses for the camera.",
                    "ja" to "カメラを見ながらのポーズです。", "hi" to "कैमरे की ओर देखते हुए पोज़।", "es" to "Poses mirando a la cámara.",
                ),
            ),
            CallActionCategory(
                "private",
                mapOf("ko" to "스페셜", "en" to "Special", "ja" to "スペシャル", "hi" to "स्पेशल", "es" to "Especial"),
                mapOf(
                    "ko" to "더 많은 행동을 준비하고 있어요.", "en" to "More actions are on the way.",
                    "ja" to "もっと多くの動きを準備しています。", "hi" to "और भी एक्शन जल्द आ रहे हैं।", "es" to "Estamos preparando más acciones.",
                ),
            ),
        )

        /** id 가 없는 줄은 버린다. 남는 게 없거나 JSON 이 깨졌으면 [DEFAULTS]. */
        fun parseList(raw: String?): List<CallActionCategory> {
            val array = raw?.trim()?.takeIf { it.isNotEmpty() }
                ?.let { runCatching { JSONArray(it) }.getOrNull() }
                ?: return DEFAULTS
            val parsed = (0 until array.length()).mapNotNull { index ->
                val row = array.optJSONObject(index) ?: return@mapNotNull null
                val id = row.optString("id").trim().lowercase().takeIf { it.isNotEmpty() && it != "null" }
                    ?: return@mapNotNull null
                CallActionCategory(id, localized(row.opt("title")), localized(row.opt("description")))
            }.distinctBy { it.id }
            return parsed.ifEmpty { DEFAULTS }
        }

        /** `{"ko": "...", "en": "..."}` 또는 문자열 하나(ko 로 본다). */
        private fun localized(value: Any?): Map<String, String> = when (value) {
            is JSONObject -> value.keys().asSequence()
                .mapNotNull { key -> value.optString(key).takeIf { it.isNotBlank() && it != "null" }?.let { key.lowercase() to it } }
                .toMap()
            is String -> value.takeIf { it.isNotBlank() }?.let { mapOf("ko" to it) }.orEmpty()
            else -> emptyMap()
        }

        private val touchKeys = setOf("cheek_cup", "cheek_poke", "cheek_squish", "double_cheek_poke")
        private val allureKeys = setOf(
            "groove_sway", "hair_flip", "hip_pop_pose", "hip_sway",
            "lip_touch_gaze", "over_shoulder_look", "shoulder_tease",
        )

        /**
         * 행동 하나의 분류 id. 서버가 준 `action_category` 가 정본이다 — 모르는 id 도 그대로 둔다
         * (서버가 탭을 늘렸을 수 있다). 탭에 없는 id 는 화면이 첫 탭에 넣는다([tabIndexOf]).
         *
         * 서버 값이 비었을 때만(구버전 응답) 현재 클립 카탈로그로 폴백한다.
         */
        fun resolveId(serverValue: String?, clipKey: String?, videoUrl: String?): String {
            val server = serverValue?.trim()?.lowercase()?.takeIf { it.isNotEmpty() && it != "null" }
            if (server != null) {
                return when (server) {
                    "cute" -> "aegyo"
                    "interaction", "interactive" -> "touch"
                    "sexy", "flirt", "seductive" -> "allure"
                    "mature" -> "private"
                    else -> server
                }
            }
            return when (normalizedKey(clipKey, videoUrl)) {
                in touchKeys -> "touch"
                in allureKeys -> "allure"
                // 모르는 이름만 보고 수위를 추측하지 않는다.
                else -> "aegyo"
            }
        }

        /** 이 분류가 몇 번째 탭인가. 목록에 없는 id 는 첫 탭(0). */
        fun tabIndexOf(categoryId: String, tabs: List<CallActionCategory>): Int =
            tabs.indexOfFirst { it.id == categoryId }.coerceAtLeast(0)

        private fun normalizedKey(clipKey: String?, videoUrl: String?): String {
            val fromUrl = videoUrl.orEmpty()
                .substringAfter("/calls/", "")
                .substringBefore('/')
                .substringBefore('?')
                .substringBefore('#')
            return (clipKey?.takeIf { it.isNotBlank() } ?: fromUrl)
                .lowercase()
                .replace(Regex("^s\\d+__"), "")
                .removeSuffix("_good")
                .removeSuffix("_bad")
        }
    }
}

/**
 * 서버 설정 한 벌을 읽은 값. 원본 맵을 그대로 들고, 키마다 오늘 값으로 떨어지는 읽기를 붙인다.
 * Android 에 기대지 않아 JVM 단위 테스트로 그대로 돈다.
 */
class RemoteConfigValues(val raw: Map<String, String> = emptyMap()) {

    private fun string(key: String): String? = raw[key]?.trim()?.takeIf { it.isNotEmpty() && it != "null" }

    /**
     * 화면 문구표(`ui.copy`). 열쇠는 앱 코드의 한국어 원문, 값은 언어별 문구.
     * 깨졌거나 없으면 빈 표 — [LocaleStore.text] 가 앱 번역으로 떨어진다.
     */
    private val copyTable: Map<String, Map<String, String>> by lazy { parseUiCopy(raw["ui.copy"]) }

    /** [korean] 원문의 [language] 문구. 서버 표에 없으면 null. */
    fun copy(korean: String, language: String): String? = copyTable[korean]?.get(language)

    /** 1 이상의 정수만 받는다. 0·음수로 한도를 없애 버리는 실수를 막는다. */
    private fun positiveInt(key: String, fallback: Int): Int =
        string(key)?.toIntOrNull()?.takeIf { it > 0 } ?: fallback

    /** "true"/"false"(대소문자 무시)·"1"/"0" 만 받는다. 그 밖의 값은 [fallback]. */
    private fun bool(key: String, fallback: Boolean): Boolean = when (string(key)?.lowercase()) {
        "true", "1" -> true
        "false", "0" -> false
        else -> fallback
    }

    /**
     * 안드로이드에서 디지털 상품(유료 숏츠·게시물·특별행동·채팅 사진)을 팔고 가격을 보일지([StorePolicy.sellsDigitalGoods]).
     * 기본은 꺼짐 — Play 심사 때 그대로다.
     */
    val androidSellsDigitalGoods: Boolean get() = bool("android.store.sells_digital_goods", DEFAULT_ANDROID_SELLS_DIGITAL_GOODS)

    /** 안드로이드에서 성인(ADULT·19+) 콘텐츠와 성인 인증 안내를 보일지([StorePolicy.adultContentEnabled]). 기본은 꺼짐. */
    val androidAdultContent: Boolean get() = bool("android.store.adult_content", DEFAULT_ANDROID_ADULT_CONTENT)

    /**
     * 서버가 안드로이드에 본인인증 잠금 캐릭터·숏츠·게시글을 내려 주는가(`android.adult_content_enabled`).
     * 서버와 같은 스위치다 — 켜지면 잠긴 항목을 자물쇠로 그리고, 누르면 본인인증 안내 시트를 띄운다.
     * 못 받으면 꺼짐.
     */
    val androidAdultContentEnabled: Boolean get() = bool("android.adult_content_enabled", false)

    /**
     * 통화 화면에 '카메라 켜기'(손짓·표정 관찰)를 띄울지. 분류기가 아직 시험 모델이라 기본은 꺼짐 —
     * 서버에서 켜면 새 빌드 없이 열린다. 디버그 빌드는 이 값과 상관없이 띄운다.
     */
    val androidCallCameraObservation: Boolean get() = bool("android.call.camera_observation", false)

    /**
     * 홈 탭(`android.home_enabled`). 켜면 첫 탭이 '홈'(배너·캐릭터 소개 목록)이 되고 탐색(넘겨보기)은
     * 홈의 '넘겨보며 찾기' 버튼으로만 연다. 못 받거나 꺼져 있으면 오늘 그대로 — 첫 탭은 '탐색'이고
     * 홈은 어디에도 없다. 지금 쓰는 사람의 첫 화면을 서버 준비 전에 바꾸지 않으려고 기본은 꺼짐.
     */
    val androidHomeEnabled: Boolean get() = bool("android.home_enabled", false)

    /**
     * 새 쇼츠 목록·재생 화면(`android.shorts_v2_enabled`). 테스터 회원에게는 서버가 꺼져 있어도 true 로 준다.
     * 못 받거나 꺼져 있으면 예전 쇼츠 화면이다.
     */
    val androidShortsV2Enabled: Boolean get() = bool("android.shorts_v2_enabled", false)

    /**
     * 숏츠 탭을 누르면 바로 한 편을 재생하고 목록은 따로 연다(`android.shorts_play_first_enabled`).
     * 테스터 회원에게는 서버가 꺼져 있어도 true 로 준다. 새 쇼츠 화면 위에서만 뜻이 있다.
     */
    val androidShortsPlayFirstEnabled: Boolean
        get() = androidShortsV2Enabled && bool("android.shorts_play_first_enabled", false)

    /** 통화 중 사용자 행동을 보고 캐릭터가 먼저 한마디 건넬지(`call.reaction.enabled`). 못 받으면 꺼짐. */
    val callReactionEnabled: Boolean get() = bool("call.reaction.enabled", false)

    /**
     * 본인인증 진입점(`android.identity_verification`): MY 카드·잠금 안내의 "본인인증하기"·구매 시 인증 안내.
     * 앱 안 본인인증(KCP WebView)으로 보내는 길이라 꺼 두고(기본) 서버에서 켠다. 켤 때 앱을 다시 배포하지
     * 않게 코드는 늘 들고 있는다.
     *
     * iOS 는 `app.identity_verification` 을 읽는다. 두 앱의 심사·공개 시점이 달라 2026-10-21 에 키를 나눴다 —
     * 안드로이드는 공용 키를 더 보지 않는다.
     */
    val identityVerificationEnabled: Boolean get() = bool("android.identity_verification", false)

    /**
     * 통화 음성 회선(`call.voice_transport`): `ws`(기본) 또는 `webrtc`. 앱 재배포 없이 되돌리는 스위치다.
     * 못 받거나 모르는 값이면 `ws` — 안드로이드 WebRTC 는 TURN 을 못 써서 회선이 안 열렸다(2026-10-20).
     */
    val callVoiceTransport: String
        get() = when (string("call.voice_transport")?.lowercase()) {
            "webrtc" -> "webrtc"
            else -> "ws"
        }

    /** 캐릭터가 먼저 반응하는 행동(관찰 키). 서버가 다시 확인한다. */
    val callReactionKeys: Set<String>
        get() = string("call.reaction.keys")?.split(',')?.map { it.trim() }?.filter { it.isNotEmpty() }?.toSet().orEmpty()

    /** 먼저 건넨 한마디 사이 최소 간격(초). 서버가 정본이고 앱은 미리 거른다. */
    val callReactionMinIntervalSeconds: Int get() = positiveInt("call.reaction.min_interval_seconds", 30)

    /** 요청 전에 기다리는 조용한 시간(초). */
    val callReactionQuietSeconds: Int get() = int("call.reaction.quiet_seconds")?.coerceAtLeast(0) ?: 2

    /**
     * 스토어 인앱결제(Play Billing)로 크레딧을 팔지(`payment.iap_enabled`). 빌드 상수
     * [com.dokilabs.android.ui.DokiConfig.PAYMENTS_ENABLED] 와 AND 로 묶인다([StorePolicy.canTopUp]) —
     * 재심사 없이 서버에서 끄고 켠다. 기본은 꺼짐.
     */
    val iapEnabled: Boolean get() = bool("payment.iap_enabled", DEFAULT_IAP_ENABLED)

    /** 통화 한 판의 턴 제한(iOS `VideoCallView.maxTurns`). */
    val callTurnLimit: Int get() = positiveInt("game.call_turn_limit", DEFAULT_CALL_TURN_LIMIT)

    /** 게스트가 앱 전체에서 보낼 수 있는 말 수(iOS `GuestCallGate.limit`). */
    val guestCallTurnLimit: Int get() = positiveInt("game.guest_call_turn_limit", DEFAULT_GUEST_CALL_TURN_LIMIT)

    /** 게스트가 펼쳐 볼 수 있는 숏츠 수(iOS `GuestShortsGate.limit`). */
    val guestShortsLimit: Int get() = positiveInt("guest.shorts_limit", DEFAULT_GUEST_SHORTS_LIMIT)

    /** 이 관계 단계부터 여자친구다. */
    val girlfriendStage: Int get() = positiveInt("game.girlfriend_stage", DEFAULT_GIRLFRIEND_STAGE)

    /** 탐색에서 앞에 세울 캐릭터 id(순서대로). 숫자가 아닌 칸은 버린다. */
    val explorePreferredOrder: List<String>
        get() = (string("explore.preferred_order") ?: DEFAULT_EXPLORE_ORDER)
            .split(',')
            .mapNotNull { it.trim().takeIf { id -> id.isNotEmpty() && id.all(Char::isDigit) } }
            .distinct()

    /**
     * 최소 지원 버전. 안드로이드 전용 키를 먼저 보고, 없으면 공용 `app.min_version`.
     * "0"(또는 빈 값)은 막지 않는다는 뜻이다 — 안드로이드 키가 "0" 이면 공용 키도 보지 않는다.
     */
    val minVersion: String?
        get() {
            val android = string("app.min_version.android")
            val value = android ?: string("app.min_version")
            return value?.takeUnless { it == "0" }
        }

    /**
     * Play 인앱 업데이트의 **유연(FLEXIBLE) 안내** 스위치(`android.in_app_update_enabled`). 키가 없으면 켜져 있다.
     * 끄면 "새 버전 받기" 안내만 멈춘다 — 최소 버전 아래의 강제 업데이트(IMMEDIATE·강제 화면)는 그대로다.
     */
    val inAppUpdateEnabled: Boolean get() = bool("android.in_app_update_enabled", true)

    val voiceGate: VoiceGateConfig get() = VoiceGateConfig.parse(raw["voice.gate"])

    val actionCategories: List<CallActionCategory> get() = CallActionCategory.parseList(raw["action.categories"])

    /**
     * 통화 화면 영상 재생 속도(`call.video_rate`, `{"default": 1.25, "characters": {"12": 1.1}}`).
     * `characters` 키는 `"id"` 또는 `"id:단계"`(예: `"5:2"`). 캐릭터·단계 값 → 캐릭터 값 → `default` 순으로 보고, 0.5~2.0 밖이거나 JSON 이 깨졌으면 null —
     * 그때 화면은 오늘 박혀 있던 속도(대기 1배·클립 1.4배)를 그대로 쓴다.
     */
    fun callVideoRate(characterId: String, stage: Int? = null): Float? {
        val json = string("call.video_rate")?.let { runCatching { JSONObject(it) }.getOrNull() } ?: return null
        fun valid(value: Any?): Float? =
            (value as? Number)?.toDouble()?.takeIf { it.isFinite() && it in 0.5..2.0 }?.toFloat()
        val characters = json.optJSONObject("characters")
        return stage?.let { valid(characters?.opt("$characterId:$it")) }
            ?: valid(characters?.opt(characterId))
            ?: valid(json.opt("default"))
    }

    /** 문의 메일. 회사 정보(`company_info`)의 메일과 맞춘다. */
    val supportEmail: String get() = string("support_email") ?: DEFAULT_SUPPORT_EMAIL

    /**
     * 앱 언어 선택지(`app.locales`). 없거나 깨졌으면 null — [LocaleStore] 가 앱에 든 기본 목록을 쓴다.
     * 서버가 받는 언어 전체가 아니라 **보여 줄** 언어다(콘텐츠·약관이 준비된 언어).
     */
    val appLocales: List<LocaleOption>? by lazy { parseAppLocales(raw["app.locales"]) }

    /** 미션 통화에서 이 턴부터 호감도 게이지를 숨긴다(`game.affinity_hidden_after_turns`). */
    val affinityHiddenAfterTurns: Int get() = positiveInt("game.affinity_hidden_after_turns", DEFAULT_AFFINITY_HIDDEN_AFTER_TURNS)

    private val affinityCategories: Map<String, Map<String, String>> by lazy { parseUiCopy(raw["game.affinity_categories"]) }

    /** 호감도 항목 [code] 의 [language] 이름(`game.affinity_categories`). 없으면 null. */
    fun affinityCategory(code: String, language: String): String? = affinityCategories[code]?.get(language)

    private val companyInfoByLanguage: Map<String, String> by lazy {
        val json = string("company_info.localized")?.let { runCatching { JSONObject(it) }.getOrNull() } ?: return@lazy emptyMap()
        json.keys().asSequence().mapNotNull { key -> json.optString(key).takeIf { it.isNotBlank() }?.let { key to it } }.toMap()
    }

    /** 사업자 정보를 [language] 항목명으로 쓴 문구(`company_info.localized`). 없으면 null. */
    fun companyInfo(language: String): String? = companyInfoByLanguage[language]

    fun int(key: String): Int? = string(key)?.toIntOrNull()
    fun text(key: String): String? = string(key)

    companion object {
        const val DEFAULT_CALL_TURN_LIMIT = 10
        const val DEFAULT_GUEST_CALL_TURN_LIMIT = 3
        const val DEFAULT_GUEST_SHORTS_LIMIT = 3
        const val DEFAULT_GIRLFRIEND_STAGE = 3
        const val DEFAULT_AFFINITY_HIDDEN_AFTER_TURNS = 7
        const val DEFAULT_EXPLORE_ORDER = "2,5,8"
        const val DEFAULT_SUPPORT_EMAIL = "owner@example.com"
        const val DEFAULT_ANDROID_SELLS_DIGITAL_GOODS = false
        const val DEFAULT_ANDROID_ADULT_CONTENT = false
        const val DEFAULT_IAP_ENABLED = false
    }
}

/**
 * 탐색 순서. iOS `SwipeView.preferredOrder` · 웹 `exploreTags` 와 같은 규칙이다 — [preferred] 에
 * 적힌 id 를 그 순서대로 앞에 세우고, 나머지는 id 오름차순이다. 숫자가 아닌 id 는 맨 뒤(서버 순서).
 */
fun <T> applyPreferredOrder(items: List<T>, preferred: List<String>, id: (T) -> String): List<T> {
    val rank = preferred.withIndex().associate { (index, value) -> value to index }
    val (front, rest) = items.partition { id(it) in rank }
    return front.sortedBy { rank.getValue(id(it)) } +
        rest.sortedWith(compareBy<T> { id(it).toLongOrNull() == null }.thenBy { id(it).toLongOrNull() ?: 0L })
}

/**
 * 앱 하나에 한 벌 있는 서버 설정. 앱이 뜰 때 한 번 받고, 필요한 화면이 [refresh] 로 다시 받는다.
 *
 * 마지막으로 받은 값은 SharedPreferences 에 남긴다 — 다음 실행에서 망이 늦어도 지난번 서버 값으로
 * 시작한다. 받기에 실패하면 들고 있던 값을 그대로 쓴다(빈 응답으로 덮지 않는다).
 */
object RemoteConfig {
    private const val PREFS = "dokilabs.remote_config"
    private const val KEY = "values"
    /** 이보다 최근에 받았으면 [ensureFresh] 가 다시 받지 않는다. */
    private const val FRESH_MS = 60_000L

    /** Compose 가 읽으면 값이 바뀔 때 다시 그린다. */
    var current: RemoteConfigValues by mutableStateOf(RemoteConfigValues())
        private set

    /** 단위 테스트에서 서버 값을 흉내 낸다. 앱 코드는 [refresh] 로만 바꾼다. */
    internal fun setForTest(values: RemoteConfigValues) {
        current = values
    }

    @Volatile private var fetchedAt = 0L
    private var preferences: android.content.SharedPreferences? = null

    /** 앱 시작 때 부른다. 저장해 둔 지난 값을 올린다. */
    fun init(context: Context) {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        preferences = prefs
        val saved = prefs.getString(KEY, null) ?: return
        decode(saved)?.let { current = RemoteConfigValues(it) }
    }

    /** 서버에서 새로 받는다. [load] 가 빈 맵을 주면(실패) 들고 있던 값을 둔다. */
    suspend fun refresh(load: suspend () -> Map<String, String>): RemoteConfigValues {
        val fetched = load()
        if (fetched.isNotEmpty()) {
            current = RemoteConfigValues(fetched)
            fetchedAt = System.currentTimeMillis()
            preferences?.edit()?.putString(KEY, encode(fetched))?.apply()
        }
        return current
    }

    /** 방금 받은 값이면 그대로, 오래됐으면 다시 받는다. 가격처럼 늦으면 곤란한 값을 읽기 전에 부른다. */
    suspend fun ensureFresh(load: suspend () -> Map<String, String>): RemoteConfigValues =
        if (System.currentTimeMillis() - fetchedAt < FRESH_MS) current else refresh(load)

    internal fun encode(values: Map<String, String>): String =
        JSONObject().apply { values.forEach { (key, value) -> put(key, value) } }.toString()

    internal fun decode(text: String): Map<String, String>? = runCatching {
        val json = JSONObject(text)
        json.keys().asSequence().associateWith { json.optString(it) }
    }.getOrNull()
}

/** `ui.copy` JSON → 원문 → (언어 → 문구). 줄마다 따로 읽어 틀린 줄만 버린다. */
internal fun parseUiCopy(raw: String?): Map<String, Map<String, String>> {
    val json = raw?.trim()?.takeIf { it.isNotEmpty() }?.let { runCatching { JSONObject(it) }.getOrNull() } ?: return emptyMap()
    return json.keys().asSequence().mapNotNull { key ->
        val texts = json.optJSONObject(key) ?: return@mapNotNull null
        val byLanguage = texts.keys().asSequence().mapNotNull { language ->
            val text = texts.optString(language).takeIf { !texts.isNull(language) && it.isNotBlank() }
            text?.let { language to it }
        }.toMap()
        if (key.isBlank() || byLanguage.isEmpty()) null else key to byLanguage
    }.toMap()
}

/**
 * 앱 언어 선택지 한 칸. [device] 는 첫 실행에 폰 언어로 고르는 규칙이다 —
 * `"zh-HK"` 는 언어와 지역을, `"yue"` 는 언어만 본다.
 */
data class LocaleOption(val tag: String, val label: String, val contentLocale: String, val device: List<String>) {
    fun matches(locale: java.util.Locale): Boolean = device.any { pattern ->
        val parts = pattern.split('-', '_')
        parts[0].equals(locale.language, ignoreCase = true) &&
            (parts.size == 1 || parts[1].equals(locale.country, ignoreCase = true))
    }
}

/** `app.locales` JSON 배열. 칸마다 tag·label·content_locale 가 있어야 하고, 남는 게 없으면 null. */
internal fun parseAppLocales(raw: String?): List<LocaleOption>? {
    val array = raw?.trim()?.takeIf { it.isNotEmpty() }?.let { runCatching { org.json.JSONArray(it) }.getOrNull() } ?: return null
    val options = (0 until array.length()).mapNotNull { index ->
        val row = array.optJSONObject(index) ?: return@mapNotNull null
        val tag = row.optString("tag").trim().takeIf { it.isNotEmpty() } ?: return@mapNotNull null
        val label = row.optString("label").trim().takeIf { it.isNotEmpty() } ?: return@mapNotNull null
        val content = row.optString("content_locale").trim().takeIf { it.isNotEmpty() } ?: return@mapNotNull null
        val device = row.optJSONArray("device")?.let { list -> (0 until list.length()).mapNotNull { list.optString(it).trim().takeIf(String::isNotEmpty) } }.orEmpty()
        LocaleOption(tag, label, content, device)
    }.distinctBy { it.tag }
    return options.ifEmpty { null }
}
