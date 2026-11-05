package com.dokilabs.android

import com.dokilabs.android.data.CallOutcome
import com.dokilabs.android.data.Partner
import com.dokilabs.android.data.CallStage
import com.dokilabs.android.data.RemoteConfig
import com.dokilabs.android.data.DokiPost
import java.time.Instant
import java.time.LocalDateTime
import java.time.OffsetDateTime
import java.time.ZoneOffset

/*
 * 화면이 쓰는 판단 중 Compose 없이 떼어 낼 수 있는 것들.
 *
 * MainActivity 안에 두면 JVM 테스트에서 부를 수 없다. 규칙이 iOS 와 어긋나면 화면을
 * 띄워 봐야 알게 되는데, 여기 두면 단위 테스트로 먼저 잡는다.
 */

/**
 * 프로필 격자에 세울 게시글. iOS `ProfileView.feedTiles` / `girlfriendOnlyTiles` 와 같은 규칙이다.
 *
 * - [girlfriendOnly] 가 false 면 공개 글, true 면 "너에게만" 글만 고른다.
 * - 최신 먼저. 시각이 없는 글은 **뒤로** 보낸다 — 앞에 두면 서버가 값을 안 준 것들이
 *   최신인 척 맨 위를 차지한다.
 * - 시각이 같으면 id 가 큰(나중에 올린) 글이 먼저다. 순서가 매번 흔들리지 않게 한다.
 */
internal fun profileGridPosts(posts: List<DokiPost>, girlfriendOnly: Boolean): List<DokiPost> =
    posts
        .filter { it.isGirlfriendOnly == girlfriendOnly }
        .map { it to postInstant(it.createdAt) }
        .sortedWith(
            compareBy<Pair<DokiPost, Instant?>> { it.second == null }
                .thenByDescending { it.second }
                .thenByDescending { it.first.id },
        )
        .map { it.first }

/**
 * created_at 을 시각으로 읽는다. 서버는 UTC ISO-8601 을 주지만, 오프셋이 붙거나 빠진
 * 꼴이 섞여도 순서가 어긋나지 않게 문자열이 아니라 시각으로 비교한다. 못 읽으면 null.
 */
private fun postInstant(raw: String?): Instant? {
    val text = raw?.trim()?.takeIf { it.isNotEmpty() } ?: return null
    return runCatching { OffsetDateTime.parse(text).toInstant() }.getOrNull()
        ?: runCatching { Instant.parse(text) }.getOrNull()
        // 오프셋이 없으면 서버 기준(UTC)으로 본다. "2026-01-01 10:00:00" 꼴도 받는다.
        ?: runCatching { LocalDateTime.parse(text.replace(' ', 'T')).toInstant(ZoneOffset.UTC) }.getOrNull()
}

/**
 * 숏츠 재생기를 처음 띄울 자리. 누른 편의 **격자 순서 그대로의** 자리에서 시작한다
 * (iOS `ShortsPlayerView.startItemID`). 목록에 없으면 첫 편.
 */
internal fun shortsStartIndex(ids: List<Int>, startId: Int?): Int =
    startId?.let { ids.indexOf(it) }?.takeIf { it >= 0 } ?: 0

/**
 * 통화에서 말을 보낼 수 있는가. iOS `VideoCallView.canSend` 와 같다 —
 * 판(callId)이 아직 없으면 보내지 않는다. 판 없이 오간 대화는 정산할 데가 없다.
 */
internal fun canSendCallTurn(draft: String, callId: Int?, turnsExhausted: Boolean, didConfess: Boolean): Boolean =
    draft.isNotBlank() && callId != null && !turnsExhausted && !didConfess

/**
 * 고백 뒤 결과. 서버가 판정한 값([ended])이 있으면 그것이 정본이다.
 *
 * 없으면(판이 없었거나 망 오류) **정산되지 않음**으로 둔다. 예전에는 여기서 앱이
 * `CallOutcome(true, …)` 를 지어내서, 서버에는 아무 기록도 없는데 "미션 성공!"이 떴다.
 */
internal fun confessionOutcome(ended: CallOutcome?, stage: Int): CallOutcome =
    ended ?: CallOutcome(
        missionCleared = false,
        stage = stage,
        resultVideoUrl = null,
        finalDialogue = null,
        settled = false,
    )

/**
 * 여자친구인가. iOS `RelationshipStage.isGirlfriend` — 관계 단계가 3(마지막)이면 여자친구다.
 * 화면 곳곳이 이 한 줄로 갈리므로(턴 제한·고백·단계 선택) 규칙을 한 곳에 둔다.
 */
internal fun isGirlfriendStage(
    stage: Int?,
    girlfriendStage: Int = RemoteConfig.current.girlfriendStage,
): Boolean = (stage ?: 0) >= girlfriendStage

/**
 * 통화를 마친 뒤 열릴 다음 관계 단계. 없으면(여자친구가 됐다) null.
 *
 * 이름·잠금은 서버 단계 카탈로그([serverStages])가 정본이다. 카탈로그를 못 받았으면
 * 앱에 박힌 목록([fallbackStages])으로 떨어진다. 특전 단계는 관계 단계가 아니므로
 * [girlfriendStage] 를 넘는 자리는 다음 단계로 치지 않는다.
 */
internal fun nextRelationshipStage(
    completed: Int,
    serverStages: List<CallStage>?,
    fallbackStages: List<CallStage>,
    girlfriendStage: Int = RemoteConfig.current.girlfriendStage,
): CallStage? {
    val next = completed + 1
    if (next > girlfriendStage) return null
    return serverStages?.firstOrNull { it.index == next }
        ?: fallbackStages.firstOrNull { it.index == next }
}

/**
 * 여자친구 통화에 쓸 단계. iOS `LastCallStage.pick` 과 같은 규칙이다.
 *
 * 여자친구는 단계를 고르지 않고 들어가므로 앱이 대신 뽑는다. 순수 난수로 뽑으면 세트가
 * 두세 벌뿐이라 같은 것이 연달아 나오기 쉽다 — "랜덤이라면서 왜 또 이거지"로 읽히므로
 * 직전에 쓴 것([last])만 빼고 뽑는다. 뺐더니 남는 게 없으면(세트가 하나뿐) 그것을 쓴다.
 * 열린 단계가 없으면 null.
 */
internal fun pickCallStage(unlocked: List<Int>, last: Int?, random: (Int) -> Int = { kotlin.random.Random.nextInt(it) }): Int? {
    if (unlocked.isEmpty()) return null
    val pool = if (unlocked.size > 1) unlocked.filter { it != last } else unlocked
    val candidates = pool.ifEmpty { unlocked }
    return candidates[random(candidates.size)]
}

/** 통화 탭 거르개. iOS `ChatListView.RelationFilter` 와 같은 셋이다. */
internal enum class CallsFilter { All, Girlfriend, Challenging }

/** 통화 탭이 그리는 두 묶음. 비어 있는 묶음은 화면이 머리말째 감춘다. */
internal data class CallsSections<T>(val girlfriends: List<T>, val challenges: List<T>) {
    val isEmpty: Boolean get() = girlfriends.isEmpty() && challenges.isEmpty()
}

/**
 * 통화 탭에 세울 행. iOS `ChatListView.visibleRows` → `visibleGirlfriends` / `visibleChallenges`.
 *
 * 검색어는 앞뒤 공백을 떼고 이름·핸들에 대소문자 없이 걸어 본다. 거르개를 고른 뒤
 * 여자친구와 도전 중으로 나눈다 — 한 목록을 두 묶음으로 나눠 세우는 게 iOS 의 배치다.
 */
internal fun <T> callsTabSections(
    rows: List<T>,
    query: String,
    filter: CallsFilter,
    name: (T) -> String,
    handle: (T) -> String,
    isGirlfriend: (T) -> Boolean,
): CallsSections<T> {
    val term = query.trim()
    val matching = if (term.isEmpty()) rows else rows.filter {
        name(it).contains(term, ignoreCase = true) || handle(it).contains(term, ignoreCase = true)
    }
    val visible = when (filter) {
        CallsFilter.All -> matching
        CallsFilter.Girlfriend -> matching.filter(isGirlfriend)
        CallsFilter.Challenging -> matching.filterNot(isGirlfriend)
    }
    return CallsSections(visible.filter(isGirlfriend), visible.filterNot(isGirlfriend))
}

/** 거르개 옆에 붙는 수. 검색어와 무관하게 **전체 목록** 기준이다(iOS `count(for:)`). */
internal fun <T> callsFilterCount(rows: List<T>, filter: CallsFilter, isGirlfriend: (T) -> Boolean): Int = when (filter) {
    CallsFilter.All -> rows.size
    CallsFilter.Girlfriend -> rows.count(isGirlfriend)
    CallsFilter.Challenging -> rows.count { !isGirlfriend(it) }
}

/**
 * 도전 중 상대 행에 적는 짧은 상태말. iOS `RelationshipStage.shortLabel` 과 같다 —
 * 아직 첫 미션 전(0·null)이면 "첫 대화 전", 그 뒤로는 관계 단계 이름.
 */
internal fun relationshipShortLabel(
    stage: Int?,
    serverLabels: Map<Int, String> = emptyMap(),
    /** 서버 단계 이름이 없을 때 마지막 단계를 "여자친구"/"남자친구" 중 무엇으로 부를지. */
    partner: Partner = Partner.Girlfriend,
): String {
    val step = stage?.takeIf { it > 0 } ?: return "첫 대화 전"
    // 서버 단계 이름이 있으면 그것. 마지막 관계 단계를 넘으면 마지막 이름(여자친구)이다.
    if (serverLabels.isNotEmpty()) {
        serverLabels[step]?.let { return it }
        val last = serverLabels.keys.max()
        if (step > last) return serverLabels.getValue(last)
    }
    val names = listOf("알아가는 중", "썸타는 중", if (partner == Partner.Boyfriend) "남자친구" else "여자친구")
    return names[(step - 1).coerceIn(0, names.size - 1)]
}
