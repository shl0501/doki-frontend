package com.dokilabs.android.call

import com.dokilabs.android.network.AffinityUpdate
import kotlinx.coroutines.delay

/** 웹 `useCallTurn` 의 호감도 폴링 간격(밀리초). 합쳐서 39초 — 평가가 그보다 늦으면 다음 턴에 따라온다. */
val TURN_AFFINITY_POLL_DELAYS_MS = listOf(1_000L, 2_000L, 4_000L, 8_000L, 12_000L, 12_000L)

/**
 * 턴이 끝난 뒤 그 턴의 호감도를 통화 정보로 따로 읽는다(웹 `useCallTurn` 과 같다).
 *
 * 턴은 대답이 확정되면 끝나고 호감도는 기다리지 않는다. 평가는 대답보다 몇 초 늦게 원장에
 * 반영되므로, 정해진 간격으로 다시 읽다가 [expectedTurn] 까지 반영된 값을 보면 멈춘다.
 * 끝까지 안 오면(칩이 없는 run, 평가 실패) 조용히 그만둔다 — 게이지만 안 바뀔 뿐 통화는 잇는다.
 *
 * 읽은 값은 매번 [onUpdate] 로 넘긴다. 더 오래된 턴의 값으로 되돌리지 않는 판단은 부르는 쪽이 한다.
 * 읽기 실패는 다음 차례에 다시 읽는다.
 */
suspend fun pollTurnAffinity(
    expectedTurn: Int,
    fetch: suspend () -> AffinityUpdate?,
    onUpdate: (AffinityUpdate) -> Unit,
    delaysMs: List<Long> = TURN_AFFINITY_POLL_DELAYS_MS,
    sleep: suspend (Long) -> Unit = { delay(it) },
) {
    for (wait in delaysMs) {
        sleep(wait)
        val latest = try {
            fetch()
        } catch (cancelled: kotlinx.coroutines.CancellationException) {
            throw cancelled
        } catch (_: Exception) {
            null
        } ?: continue
        onUpdate(latest)
        if (latest.turnNo >= expectedTurn) return
    }
}
