package com.dokilabs.android

import com.dokilabs.android.data.CallOutcome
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
