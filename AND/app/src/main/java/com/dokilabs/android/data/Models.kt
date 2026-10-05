package com.dokilabs.android.data

import java.text.NumberFormat
import java.util.Currency
import java.util.Locale

/** 서버 금액·통화는 그대로 두고 표시 형식만 현재 앱 언어에 맞춘다. */
fun formatCurrency(amount: Int, currencyCode: String = "KRW"): String =
    NumberFormat.getCurrencyInstance(Locale.getDefault()).apply {
        currency = Currency.getInstance(currencyCode)
        if (currencyCode == "KRW" || currencyCode == "JPY") {
            minimumFractionDigits = 0
            maximumFractionDigits = 0
        }
    }.format(amount)

/**
 * 받침 유무에 맞는 조사를 붙인다. iOS `String.withParticle` 과 같은 규칙이다.
 *
 * 한글 음절 영역 밖(영문·숫자 등)은 판단할 근거가 없다. 받침 없는 쪽으로 읽는 편이
 * 어색함이 덜하다("Vivian가"보다 "Vivian이"가 더 튄다... 의 반대 — iOS 주석 참조).
 */
fun String.withParticle(withFinal: String, withoutFinal: String): String {
    val last = lastOrNull()?.code ?: return this
    if (last !in 0xAC00..0xD7A3) return this + withoutFinal
    return this + if ((last - 0xAC00) % 28 == 0) withoutFinal else withFinal
}

data class DokiCharacter(
    val id: String,
    val name: String,
    val handle: String,
    val description: String,
    val followers: String,
    val posts: Int,
    val online: Boolean,
    val hue: Float,
    val imageUrl: String? = null,
    val videoUrl: String? = null,
    val stage: Int? = null,
    val age: String? = null,
    val job: String? = null,
    val tags: List<String> = emptyList(),
    val isFollowing: Boolean = false,
    /**
     * 통화 버튼을 열어 줄지. 영상 세트나 대화 콘텐츠가 아직 없는 캐릭터는 false 다.
     * 서버가 정본이고, 값을 모르는 자리에서는 열어 둔다(서버가 다시 막는다).
     * iOS `Character.callEnabled` 와 같다.
     */
    val callEnabled: Boolean = true,
    /** 프로필 카드 뒷면에 쓰는 상세 정보. 목록 응답과 구버전 서버에는 없어서 기본값이 비어 있다. */
    val profileCard: DokiProfileCard = DokiProfileCard(),
)

/**
 * `GET /api/v1/characters/{id}` 가 내려주는 프로필 카드 정보.
 *
 * 전부 선택 필드다 — 구버전 서버는 키 자체를 안 보낸다. 직업(job)은 [DokiCharacter.job] 에 있다.
 */
data class DokiProfileCard(
    val mbti: String? = null,
    val height: String? = null,
    val hobby: String? = null,
    val likes: String? = null,
    val favoriteFoods: String? = null,
    val favoriteDrink: String? = null,
    val dislikes: String? = null,
    val idealDate: String? = null,
    val everydayHabit: String? = null,
    /** tmi_items 이전의 한 줄짜리 TMI. tmi_items 가 비었을 때만 쓴다. */
    val tmi: String? = null,
    val tmiItems: List<DokiTmiItem> = emptyList(),
    /** 서버가 내려준 콘텐츠 언어("ko"|"en"|"ja"). 화면에는 쓰지 않는다. */
    val contentLocale: String? = null,
) {
    /** 화면에 그릴 TMI 줄. tmi_items 가 없으면 예전 tmi 문자열 하나를 열린 줄로 보여 준다. */
    val displayTmiItems: List<DokiTmiItem>
        get() = tmiItems.ifEmpty {
            tmi?.takeIf { it.isNotBlank() }
                ?.let { listOf(DokiTmiItem(text = it, revealStage = 0, locked = false)) }
                .orEmpty()
        }

    /** 키가 숫자만 오면 단위를 붙인다. 서버가 이미 "165cm" 처럼 주면 그대로 둔다. */
    val displayHeight: String?
        get() = height?.trim()?.takeIf { it.isNotEmpty() }
            ?.let { if (it.all { c -> c.isDigit() || c == '.' }) "${it}cm" else it }

    val isEmpty: Boolean
        get() = listOf(mbti, height, hobby, likes, favoriteFoods, favoriteDrink, dislikes, idealDate, everydayHabit, tmi)
            .all { it.isNullOrBlank() } && tmiItems.isEmpty()
}

/** 잠긴 항목은 [text] 가 null 이고, [revealStage] 스테이지를 완료해야 열린다. */
data class DokiTmiItem(
    val text: String?,
    val revealStage: Int,
    val locked: Boolean,
)

data class DokiPost(
    val id: Int,
    val characterId: String,
    val characterName: String,
    val time: String,
    val text: String?,
    val likes: Int,
    val liked: Boolean = false,
    val imageUrl: String? = null,
    val fullUrl: String? = null,
    val isVideo: Boolean = false,
    val isGirlfriendOnly: Boolean = false,
    val createdAt: String? = null,
    /**
     * 게시글에 묶인 미디어 전부(서버 `media_urls` / `media_types` 순서 그대로).
     * iOS `GalleryPost.items` 와 같다 — 뷰어가 가로로 넘기며 본다. 비어 있으면 [fullUrl] 한 장이다.
     */
    val media: List<PostMedia> = emptyList(),
)

/** 게시글 미디어 한 장. iOS `GalleryPost.Item`. */
data class PostMedia(val url: String, val isVideo: Boolean)

enum class MessageKind { Normal, Divider, Call, Photo }

/** 캐릭터가 보낸 사진 한 장. iOS `ChatPhoto` 와 같은 필드다. `message_type == "photo"` 행에만 있다. */
data class ChatPhoto(
    val url: String?,
    val title: String?,
    val locked: Boolean,
    val unlockCost: Int?,
)

data class ChatMessage(
    val id: Int,
    val fromMe: Boolean,
    val text: String,
    val kind: MessageKind = MessageKind.Normal,
    /** 서버가 준 ISO-8601 시각(UTC). 이력 정렬 근거이므로 화면에 쓰지 않아도 들고 있는다. */
    val createdAt: String? = null,
    val photo: ChatPhoto? = null,
)

data class ChatRow(
    val id: Int,
    val character: DokiCharacter,
    val preview: String,
    val time: String,
    val urgent: Boolean,
)

data class ShortItem(
    val id: Int,
    val character: DokiCharacter,
    val caption: String,
    val sound: String,
    val likes: Int,
    val comments: Int,
    val thumbnailUrl: String? = null,
    val videoUrl: String? = null,
    val liked: Boolean = false,
    /**
     * 사진 게시물도 쇼츠 목록에 섞여 온다. 재생기에 넣으면 검은 화면만 뜨므로 그림 한 장을
     * 그리고, 격자에서도 표시를 달리한다. iOS `ShortItem.isPhoto` 와 같다.
     */
    val isPhoto: Boolean = false,
)

data class LikedShort(
    val id: Int,
    val characterId: String,
    val characterName: String,
    val caption: String,
    val thumbnailUrl: String?,
)

data class LikedGalleryMedia(
    val id: String,
    val galleryId: Int,
    val characterId: String,
    val isVideo: Boolean,
    val thumbnailUrl: String?,
    val fullUrl: String?,
)

data class MemberProfile(
    val id: Int,
    val email: String?,
    val nickname: String?,
    val creditBalance: Int,
    val followingCount: Int,
    val birthDate: String?,
    val gender: String?,
    val preferredLocale: String?,
)

/** GET /api/v1/identity/me — 휴대폰 본인인증 상태. 인증 자체는 웹에서만 한다. */
data class IdentityStatus(
    val verified: Boolean,
    val isAdult: Boolean,
)

data class CreditHistoryItem(
    val id: Int,
    val transactionType: String?,
    val changeAmount: Int?,
    val paidAmount: Int?,
    val freeAmount: Int?,
    val createdAt: String,
    val expiresAt: String?,
)

data class NoticeItem(
    val id: Int,
    val title: String,
    val body: String,
    val isPinned: Boolean,
    val createdAt: String,
)

data class BlockedCharacter(
    val characterId: Int,
    val name: String?,
)

data class TermsDocument(
    val key: String,
    val version: Int,
    val title: String,
    val body: String,
)

data class SubscriptionPlan(
    val id: String,
    val name: String,
    val priceLabel: String,
    val periodLabel: String?,
    val tagline: String,
    val dailyCredits: Int,
    val badge: String?,
    val highlight: Boolean,
    val features: List<String>,
)

/** 통화 한 판의 정산 결과. 판정은 서버가 한다. */
data class CallOutcome(
    val missionCleared: Boolean,
    val stage: Int,
    val resultVideoUrl: String?,
    val finalDialogue: String?,
    /** 서버가 실제로 판정했는가. false 면 정산을 거부한 것이라 성패를 말할 수 없다. */
    val settled: Boolean = true,
)

/** 통화 중 고를 수 있는 행동 하나 (서버 special-clips). */
data class CallActionItem(
    val id: Int,
    val label: String,
    val description: String,
    val videoUrl: String?,
    val clipKey: String?,
    val category: CallActionCategory,
    val accessTier: String,
    val audienceRating: String,
    val assetRef: String?,
    val locked: Boolean,
    val lockReason: String?,
    val owned: Boolean,
    val creditPrice: Int?,
)

/**
 * iOS `CallActionCategory`와 순서·분류 규칙을 공유하는 특별 행동의 네 구역.
 *
 * **표시 이름은 분류값(enum 이름)과 따로 간다** — 서버·웹·DB 는 여전히 `allure`·`private`
 * 로 주고받고, 바뀌는 것은 앱이 보여 주는 낱말뿐이다.
 *
 * 2026-09-29: '섹시'·'프라이빗'·'터치' 를 중립적인 말로 바꿨다. App Store 1.1.4 재리젝 후
 * 실제 클립을 받아 본 결과 내용은 카페에서 턱 괴고 머리 넘기는 포즈였다 — 문제는 영상이
 * 아니라 **탭에 적힌 낱말**이었다. 기능은 그대로 두고 이름만 고친다.
 */
enum class CallActionCategory(val title: String, val description: String) {
    Aegyo("애교", "가볍고 귀여운 반응을 볼 수 있어요."),
    Touch("장난", "장난스럽게 다가오는 반응이에요."),
    Allure("포즈", "카메라를 보며 짓는 포즈예요."),
    Private("스페셜", "더 많은 행동을 준비하고 있어요."),
    ;

    companion object {
        private val touchKeys = setOf("cheek_cup", "cheek_poke", "cheek_squish", "double_cheek_poke")
        private val allureKeys = setOf(
            "groove_sway", "hair_flip", "hip_pop_pose", "hip_sway",
            "lip_touch_gaze", "over_shoulder_look", "shoulder_tease",
        )

        /** 서버 지정값이 정본이고, 구버전 응답만 현재 클립 카탈로그로 폴백한다. */
        fun resolve(serverValue: String?, clipKey: String?, videoUrl: String?): CallActionCategory {
            when (serverValue?.trim()?.lowercase()) {
                "aegyo", "cute" -> return Aegyo
                "touch", "interaction", "interactive" -> return Touch
                "allure", "sexy", "flirt", "seductive" -> return Allure
                "private", "mature" -> return Private
            }

            val key = normalizedKey(clipKey, videoUrl)
            return when (key) {
                in touchKeys -> Touch
                in allureKeys -> Allure
                // 모르는 이름만 보고 수위를 추측하지 않는다.
                else -> Aegyo
            }
        }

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

data class CallStage(
    val index: Int,
    val title: String,
    val subtitle: String,
    val locked: Boolean = false,
    /** 이미 깬 단계. 관계는 되돌아가지 않으므로 다시 고를 수 없다 (iOS `isCleared`). */
    val cleared: Boolean = false,
    /** 바로 아래 관계 단계 이름. 잠긴 이유를 설명할 때 쓴다 (iOS `previousName`). */
    val previousName: String? = null,
) {
    /** 지금 고를 수 있는가. 열려 있고 아직 안 깬 단계 — 딱 지금 자리 하나뿐이다. */
    val playable: Boolean get() = !locked && !cleared
}

object StaticData {
    val plans = listOf(
        SubscriptionPlan("free", "무료", formatCurrency(0), null, "가볍게 시작", 3, null, false, listOf("기본 채팅", "매일 3 크레딧", "일부 숏츠 감상")),
        SubscriptionPlan("light", "라이트", formatCurrency(9_900), "월", "매일 조금 더 가까이", 20, "추천", true, listOf("영상통화 크레딧", "관계 단계 해금", "우선 응답")),
        SubscriptionPlan("premium", "프리미엄", formatCurrency(29_000), "월", "가장 깊은 몰입", 70, "인기", false, listOf("고급 통화 연출", "독점 클립", "모닝콜")),
    )

    fun stagesFor(character: DokiCharacter): List<CallStage> {
        val reached = maxOf(character.stage ?: 1, 1)
        return listOf(
            CallStage(1, "알아가는 중", "${character.name}와 가볍게 인사하고 분위기를 맞춰요.", locked = reached < 1),
            CallStage(2, "썸타는 중", "오늘 있었던 일과 속마음을 더 길게 나눠요.", locked = reached < 2),
            CallStage(3, "여자친구", "서로의 감정을 확인하는 깊은 통화예요.", locked = reached < 3),
        )
    }
}
