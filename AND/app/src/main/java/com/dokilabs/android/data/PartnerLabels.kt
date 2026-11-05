package com.dokilabs.android.data

/**
 * 이 캐릭터가 회원에게 어떤 연인이 되는지. 서버 캐릭터 응답의 `partner` 칸
 * (`girlfriend` | `boyfriend`)이 정본이다 — 서버가 `gender` 를 정규화해 준다.
 *
 * 칸이 없거나(구버전 서버) 모르는 값이면 [Girlfriend]. 지금까지의 화면이 그대로 보인다.
 */
enum class Partner {
    Girlfriend,
    Boyfriend;

    companion object {
        fun fromWire(raw: String?): Partner =
            if (raw?.trim()?.lowercase() == "boyfriend") Boyfriend else Girlfriend
    }
}

/**
 * 관계 호칭이 들어가는 화면 글자는 전부 여기서 고른다("여자친구 만들기" ↔ "남자친구 만들기").
 *
 * 모든 글자는 [LocaleStore.text] 를 지나므로 서버 문구표(`ui.copy`)가 한국어 원문을 키로
 * 덮을 수 있다. 번역 누락 테스트가 읽을 수 있게 한국어 원문은 호출 자리에 글자 그대로 둔다.
 *
 * 여러 캐릭터를 함께 가리키는 자리(통화 탭 거르개·묶음 제목, MY 의 "내 여자친구")는 [group] 으로
 * 고른다: 모두 여자친구면 예전 글자 그대로, 모두 남자친구면 남자친구, 섞이면 중립어 "연인".
 */
object PartnerLabels {
    /** 딱지·단계 사다리·묶음 제목에 쓰는 호칭 하나("여자친구"/"남자친구"). */
    fun title(partner: Partner): String = when (partner) {
        Partner.Girlfriend -> LocaleStore.text("여자친구", "Girlfriend")
        Partner.Boyfriend -> LocaleStore.text("남자친구", "Boyfriend")
    }

    /** 아직 연인이 아닐 때 통화 버튼("여자친구 만들기"). */
    fun makeCouple(partner: Partner): String = when (partner) {
        Partner.Girlfriend -> LocaleStore.text("여자친구 만들기", "Become a couple")
        Partner.Boyfriend -> LocaleStore.text("남자친구 만들기", "Become a couple")
    }

    /** 연인이 된 뒤 프로필 통화 버튼. */
    fun callPartner(partner: Partner): String = when (partner) {
        Partner.Girlfriend -> LocaleStore.text("여자친구와 통화하기", "Call your girlfriend")
        Partner.Boyfriend -> LocaleStore.text("남자친구와 통화하기", "Call your boyfriend")
    }

    fun chatLocked(partner: Partner): String = when (partner) {
        Partner.Girlfriend -> LocaleStore.text("여자친구가 되면 채팅할 수 있어요", "Chat unlocks once you become a couple")
        Partner.Boyfriend -> LocaleStore.text("남자친구가 되면 채팅할 수 있어요", "Chat unlocks once you become a couple")
    }

    fun onlyYouLocked(partner: Partner): String = when (partner) {
        Partner.Girlfriend -> LocaleStore.text("여자친구가 되면 너에게만 보여줄게", "Become a couple to unlock these posts")
        Partner.Boyfriend -> LocaleStore.text("남자친구가 되면 너에게만 보여줄게", "Become a couple to unlock these posts")
    }

    /** 마지막 단계 미션의 목표 한 줄. */
    fun becomeObjective(partner: Partner): String = when (partner) {
        Partner.Girlfriend -> LocaleStore.text("여자친구가 되어라", "Make her your girlfriend")
        Partner.Boyfriend -> LocaleStore.text("남자친구가 되어라", "Make him your boyfriend")
    }

    fun specialActionsLocked(partner: Partner): String = when (partner) {
        Partner.Girlfriend -> LocaleStore.text("여자친구가 되면 특별 행동이 열려요", "Special actions unlock once she's your girlfriend")
        Partner.Boyfriend -> LocaleStore.text("남자친구가 되면 특별 행동이 열려요", "Special actions unlock once he's your boyfriend")
    }

    fun unlocksAsPartner(partner: Partner): String = when (partner) {
        Partner.Girlfriend -> LocaleStore.text("여자친구가 되면 열려요", "Unlocks once she's your girlfriend")
        Partner.Boyfriend -> LocaleStore.text("남자친구가 되면 열려요", "Unlocks once he's your boyfriend")
    }

    /** 마지막 단계를 넘긴 통화 결과 한 줄. */
    fun became(partner: Partner): String = when (partner) {
        Partner.Girlfriend -> LocaleStore.text("여자친구가 되었어요", "She's now your girlfriend")
        Partner.Boyfriend -> LocaleStore.text("남자친구가 되었어요", "He's now your boyfriend")
    }

    /** 연인이 된 순간의 축하 화면 본문. */
    fun becameReveal(partner: Partner): String = when (partner) {
        Partner.Girlfriend -> LocaleStore.text("여자친구가 되었어요.\n서로의 하루에 조금 더 가까이.", "She's your girlfriend now.\nA little closer to each other's days.")
        Partner.Boyfriend -> LocaleStore.text("남자친구가 되었어요.\n서로의 하루에 조금 더 가까이.", "He's your boyfriend now.\nA little closer to each other's days.")
    }

    /**
     * 여러 캐릭터를 한 말로 부를 때의 호칭. 모두 같으면 그 호칭, 섞이면 null(중립어를 쓴다).
     * 비어 있으면 여자친구 — 예전 화면과 같다.
     */
    fun group(partners: Collection<Partner>): Partner? = when {
        partners.isEmpty() -> Partner.Girlfriend
        partners.all { it == Partner.Girlfriend } -> Partner.Girlfriend
        partners.all { it == Partner.Boyfriend } -> Partner.Boyfriend
        else -> null
    }

    /** 통화 탭 거르개·묶음 제목. 섞이면 "연인". */
    fun groupTitle(partners: Collection<Partner>): String =
        group(partners)?.let(::title) ?: LocaleStore.text("연인", "Partner")

    /** MY 탭 묶음 제목("내 여자친구"). 섞이면 "내 연인". */
    fun myGroupTitle(partners: Collection<Partner>): String = when (group(partners)) {
        Partner.Girlfriend -> LocaleStore.text("내 여자친구", "My girlfriends")
        Partner.Boyfriend -> LocaleStore.text("내 남자친구", "My boyfriends")
        null -> LocaleStore.text("내 연인", "My partners")
    }

    /** 모닝콜 소개 한 줄. */
    fun morningCallTeaser(partners: Collection<Partner>): String = when (group(partners)) {
        Partner.Girlfriend -> LocaleStore.text("아침마다 여자친구가 깨워줘요", "Wake up to a call from your girlfriend")
        Partner.Boyfriend -> LocaleStore.text("아침마다 남자친구가 깨워줘요", "Wake up to a call from your boyfriend")
        null -> LocaleStore.text("아침마다 연인이 깨워줘요", "Wake up to a call from your partner")
    }

    fun morningCallLocked(partners: Collection<Partner>): String = when (group(partners)) {
        Partner.Girlfriend -> LocaleStore.text("여자친구가 되면 신청할 수 있어요", "Available once you become a couple")
        Partner.Boyfriend -> LocaleStore.text("남자친구가 되면 신청할 수 있어요", "Available once you become a couple")
        null -> LocaleStore.text("연인이 되면 신청할 수 있어요", "Available once you become a couple")
    }

    fun morningCallNoPartner(partners: Collection<Partner>): String = when (group(partners)) {
        Partner.Girlfriend -> LocaleStore.text("아직 여자친구가 없어요.\n통화로 관계를 올리면 그때부터 신청할 수 있어요.", "You don't have a girlfriend yet.\nGrow your relationship through calls to unlock morning calls.")
        Partner.Boyfriend -> LocaleStore.text("아직 남자친구가 없어요.\n통화로 관계를 올리면 그때부터 신청할 수 있어요.", "You don't have a boyfriend yet.\nGrow your relationship through calls to unlock morning calls.")
        null -> LocaleStore.text("아직 연인이 없어요.\n통화로 관계를 올리면 그때부터 신청할 수 있어요.", "You don't have a partner yet.\nGrow your relationship through calls to unlock morning calls.")
    }
}
