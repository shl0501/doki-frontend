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
    /**
     * 본인인증 전이라 아직 못 만나는 캐릭터(서버 `locked`). 서버가 얼굴 축소본만 주고 영상은 주지 않는다.
     * 누르면 프로필·통화 대신 본인인증 안내 시트를 띄운다([ContentLock]).
     */
    val locked: Boolean = false,
    /** 서버 `lock_reason`(`identity_verification_required` 등). 열려 있으면 null. */
    val lockReason: String? = null,
    /** 관계 호칭(서버 `partner`). 구버전 서버는 칸이 없어 여자친구다. 문구는 [PartnerLabels]. */
    val partner: Partner = Partner.Girlfriend,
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
    /** 유료 필드(서버 `is_paid`·`locked`·`product_id`·`price_version`·`unlock_cost`). */
    val paid: PaidFields = PaidFields(),
    /** 서버가 준 이용 등급("ALL"|"ADULT"). */
    val audienceRating: String = "ALL",
    /** 본인인증 잠금 사유(서버 `lock_reason`). 열려 있으면 null. 유료 잠금과 별개다. */
    val lockReason: String? = null,
) {
    /** 아직 안 산 유료 글이면 그 상품. 잠겼어도 상품 정보가 없으면 null 이다. */
    val paidOffer: PaidOffer? get() = paidOfferOf(paid)

    /** 본인인증 전이라 못 보는 글. 서버가 원본 주소 없이 흐린 사본만 준다. */
    val adultLocked: Boolean
        get() = lockReason != null || (
            audienceRating.equals("ADULT", ignoreCase = true) && paidOffer == null &&
                fullUrl.isNullOrBlank() && media.isEmpty()
            )
}

/** 게시글 미디어 한 장. iOS `GalleryPost.Item`. */
data class PostMedia(val url: String, val isVideo: Boolean)

enum class MessageKind { Normal, Divider, Call, Photo }

/**
 * 캐릭터가 보낸 사진 한 장. `message_type == "photo"` 행에만 있다.
 * 잠긴 사진은 [url] 이 null 이고 서버가 흐리게 만든 사본 [previewUrl] 만 온다. 해제는 [photoId] 로 한다.
 */
data class ChatPhoto(
    val url: String?,
    val title: String?,
    val locked: Boolean,
    val unlockCost: Int?,
    val photoId: Int? = null,
    val previewUrl: String? = null,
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
    /** 유료 필드. 잠긴 편은 서버가 재생 주소를 안 주고 [thumbnailUrl] 에 흐린 사본을 준다. */
    val paid: PaidFields = PaidFields(),
    /** 서버가 준 이용 등급("ALL"|"ADULT"). */
    val audienceRating: String = "ALL",
    /** 본인인증 잠금 사유(서버 `lock_reason`). 열려 있으면 null. 유료 잠금(`paid`)과 별개다. */
    val lockReason: String? = null,
    /** 원본 가로·세로(px). 목록 칸 높이를 영상을 받기 전에 정하는 데 쓴다. 서버에 없으면 null. */
    val width: Int? = null,
    val height: Int? = null,
) {
    /** 가로÷세로. 크기를 모르면 null. */
    val aspect: Float?
        get() = if ((width ?: 0) > 0 && (height ?: 0) > 0) width!!.toFloat() / height!! else null

    /** 아직 안 산 유료 편이면 그 상품. */
    val paidOffer: PaidOffer? get() = paidOfferOf(paid)

    /** 성인 인증 전이라 못 보는 편. 유료 잠금이 아닌데 볼 주소가 없는 성인 편이다. */
    val adultLocked: Boolean
        get() = lockReason != null || (
            audienceRating.equals("ADULT", ignoreCase = true) && paidOffer == null &&
                videoUrl.isNullOrBlank()
            )
}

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
    val contentLocale: String? = null,
)

/** GET /api/v1/identity/me — 휴대폰 본인인증 상태. 인증은 앱 안 WebView 의 KCP 창에서 한다. */
data class IdentityStatus(
    val verified: Boolean,
    val isAdult: Boolean,
    /**
     * 성인 잠금 위에 무엇을 띄울지(서버 `adult_gate`). null 이면 이미 열려 있다.
     * identity=본인인증(국내) · self_declare=해외 "18세 이상" 확인 · blocked=이 지역 불가 · underage=연령 미달.
     */
    val adultGate: String? = "identity",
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
    val id: Int? = null,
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
    /** 분류 id(`aegyo`·`touch`·… 서버 `action_category`). 탭 이름은 [RemoteConfigValues.actionCategories] 가 정한다. */
    val category: String,
    val accessTier: String,
    val audienceRating: String,
    val assetRef: String?,
    val locked: Boolean,
    val lockReason: String?,
    val owned: Boolean,
    val creditPrice: Int?,
)

/** 특별행동 목록에 붙은 잠금 사유: 여자친구가 되어야 열린다(서버 `girlfriend_required`). */
const val GIRLFRIEND_REQUIRED_REASON = "girlfriend_required"

/**
 * 특별행동 목록 한 벌(`GET /characters/{id}/special-clips`).
 *
 * - [girlfriend]: 서버가 판정한 여자친구 여부. 구버전 서버는 보내지 않아 null.
 * - [lockedReason]: 목록 전체 잠금. `girlfriend_required` 면 시트 전체를 잠근다. null 이면 잠금 없음.
 */
data class CallActionList(
    val items: List<CallActionItem>,
    val girlfriend: Boolean? = null,
    val lockedReason: String? = null,
) {
    /** 여자친구 전이라 시트 전체가 잠겼다. */
    val girlfriendLocked: Boolean get() = lockedReason == GIRLFRIEND_REQUIRED_REASON

    companion object {
        /** 최상위 `girlfriend`·`locked_reason` 을 너그럽게 읽는다. 없거나 모양이 틀리면 null. */
        fun parseMeta(root: org.json.JSONObject, items: List<CallActionItem>): CallActionList {
            val girlfriend = when (val raw = root.opt("girlfriend")) {
                is Boolean -> raw
                is String -> raw.lowercase().takeIf { it == "true" || it == "false" }?.toBoolean()
                else -> null
            }
            val reason = if (root.isNull("locked_reason")) null
                else root.optString("locked_reason").trim().lowercase().takeIf { it.isNotEmpty() && it != "null" }
            return CallActionList(items, girlfriend, reason)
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

/**
 * 캐릭터별 관계 단계 이름(서버 캐릭터 상세의 `stages[].label`). 상세를 받을 때마다 채워진다.
 *
 * 앱에 박힌 "알아가는 중·썸타는 중·여자친구" 대신 이것을 먼저 쓴다 — 단계 이름을 바꿔도 앱을
 * 다시 낼 필요가 없다. 아직 상세를 안 받은 캐릭터는 비어 있고, 그때는 박힌 이름으로 떨어진다.
 */
object StageLabels {
    private val labels = androidx.compose.runtime.mutableStateMapOf<String, Map<Int, String>>()

    fun record(characterId: String, values: Map<Int, String>) {
        if (values.isNotEmpty()) labels[characterId] = values
    }

    fun of(characterId: String): Map<Int, String> = labels[characterId].orEmpty()
}

/**
 * 회원·캐릭터 쌍의 관계 단계 캐시. iOS `RelationshipStage`(전역 캐시)·웹 `stageStore` 대응. 2026-10-21
 *
 * 예전 안드로이드는 화면마다 들고 다니는 [DokiCharacter.stage] 만 봤다. 그 값은 그 객체를 받은
 * 순간의 사진이라, 마지막 단계를 깨 여자친구가 된 뒤에도 탐색·프로필에서 받아 둔 캐릭터는 2단계로
 * 남았다 — 그 캐릭터로 통화를 걸면 단계 선택(도전) 화면과 호감도 게이지가 다시 떴다. iOS·웹은 서버가
 * 준 단계를 캐릭터 id 로 한곳에 모아 두고 거기서 읽어서 바로 여자친구 모드로 바뀐다.
 *
 * 값은 **오르기만 한다**(max 병합). 관계는 내려가지 않으므로 낮은 값은 '내 응답이 아니다'라는 뜻이다
 * (토큰 없이 부른 조회가 0 을 준 적이 있다). 주인이 바뀔 때(세션 교체)만 비운다.
 */
object RelationshipStages {
    private val stages = androidx.compose.runtime.mutableStateMapOf<String, Int>()

    @Synchronized fun record(characterId: String, stage: Int?) {
        if (stage == null || stage <= 0 || characterId.isBlank()) return
        if (stage > (stages[characterId] ?: 0)) stages[characterId] = stage
    }

    fun of(characterId: String): Int? = stages[characterId]

    /** 이 캐릭터에 대해 아는 가장 높은 단계. 객체가 들고 온 값과 캐시 중 큰 쪽이다. */
    fun effective(character: DokiCharacter): Int? =
        listOfNotNull(character.stage, stages[character.id]).maxOrNull()

    fun clear() {
        stages.clear()
    }
}

/** 단계 목록(이름은 앱에 박힌 기본값). 서버 단계 카탈로그를 못 받았을 때만 쓴다. */
object StaticData {
    val plans: List<SubscriptionPlan> get() {
        fun t(ko: String, en: String) = LocaleStore.text(ko, en)
        return listOf(
            SubscriptionPlan("free", t("무료", "Free"), formatCurrency(0), null, t("가볍게 시작", "Start light"), 3, null, false, listOf(t("기본 채팅", "Basic chat"), t("매일 3 크레딧", "3 credits daily"), t("일부 숏츠 감상", "Watch some shorts"))),
            SubscriptionPlan("light", t("라이트", "Light"), formatCurrency(9_900), t("월", "month"), t("매일 조금 더 가까이", "A little closer every day"), 20, t("추천", "Recommended"), true, listOf(t("영상통화 크레딧", "Video call credits"), t("관계 단계 해금", "Unlock relationship stages"), t("우선 응답", "Priority replies"))),
            SubscriptionPlan("premium", t("프리미엄", "Premium"), formatCurrency(29_000), t("월", "month"), t("가장 깊은 몰입", "The deepest immersion"), 70, t("인기", "Popular"), false, listOf(t("고급 통화 연출", "Premium call effects"), t("독점 클립", "Exclusive clips"), t("모닝콜", "Wake-up call"))),
        )
    }

    fun stagesFor(character: DokiCharacter): List<CallStage> {
        val reached = maxOf(character.stage ?: 1, 1)
        return listOf(
            CallStage(1, LocaleStore.text("알아가는 중", "Getting to know"), LocaleStore.text("{name}와 가볍게 인사하고 분위기를 맞춰요.", "Say a light hello to {name} and get a feel for the mood.").replace("{name}", character.name), locked = reached < 1),
            CallStage(2, LocaleStore.text("썸타는 중", "More than friends"), LocaleStore.text("오늘 있었던 일과 속마음을 더 길게 나눠요.", "Share more about your day and how you really feel."), locked = reached < 2),
            CallStage(3, PartnerLabels.title(character.partner), LocaleStore.text("서로의 감정을 확인하는 깊은 통화예요.", "A deep call where you confirm how you feel about each other."), locked = reached < 3),
        )
    }
}

/*
 * 홈 탭(`android.home_enabled`)이 쓰는 값들. 서버가 새로 내려주는 응답이라 전부 없어도 되게 읽는다
 * ([com.dokilabs.android.network.parseHomeBanners] 등).
 */

/**
 * 배너를 눌렀을 때 갈 곳. `type` 은 서버 값 그대로 든다 — 모르는 값이면 화면이 아무것도 하지 않는다
 * (서버가 앱보다 먼저 새 종류를 보낼 수 있다).
 */
data class HomeBannerLink(val type: String, val value: String?) {
    companion object {
        val NONE = HomeBannerLink("none", null)
    }
}

data class HomeBanner(
    val id: Int,
    val badge: String?,
    val title: String,
    val subtitle: String?,
    val imageUrl: String?,
    val link: HomeBannerLink,
)

/** 캐릭터 소개 칩 하나. `key` 는 `GET /characters?category=` 에 그대로 돌려보낸다. */
data class CharacterCategory(val key: String, val label: String)

/** 칩 줄. `categories` 가 비면 화면은 칩 줄을 통째로 숨긴다. */
data class CharacterCategories(val allLabel: String, val categories: List<CharacterCategory>)

/** 홈 캐릭터 소개 한 줄. 목록 카드에만 오는 소개 한 줄(tagline)과 사진 딱지(badge)를 함께 든다. */
data class HomeCharacterRow(
    val character: DokiCharacter,
    val tagline: String?,
    val badge: String?,
    /** 인기순 이번 주 순위(1부터). 서버 순위 스위치가 꺼져 있거나 다른 정렬이면 null. */
    val rank: Int? = null,
    /** 지난주 대비 오른 칸 수(내려가면 음수). 지난주 기록이 없으면 null — 표시하지 않는다. */
    val rankChange: Int? = null,
)
