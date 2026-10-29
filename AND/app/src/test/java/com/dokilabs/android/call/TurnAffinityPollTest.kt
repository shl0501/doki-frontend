package com.dokilabs.android.call

import com.dokilabs.android.network.AffinityUpdate
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Test

class TurnAffinityPollTest {
    private fun update(turnNo: Int) = AffinityUpdate(score = turnNo * 10, target = 100, turnNo = turnNo, turnTotal = 3, topCategory = null)

    @Test fun stopsOnceTheExpectedTurnIsReflected() = runBlocking {
        val answers = ArrayDeque(listOf(update(2), update(3), update(3)))
        val seen = mutableListOf<Int>()
        var fetches = 0
        pollTurnAffinity(3, fetch = { fetches++; answers.removeFirst() }, onUpdate = { seen += it.turnNo }, sleep = {})
        assertEquals(2, fetches)
        assertEquals(listOf(2, 3), seen)
    }

    @Test fun givesUpQuietlyWhenTheTurnNeverArrives() = runBlocking {
        // 칩을 내지 않는 run: 호감도가 끝내 그 턴까지 오지 않는다. 정해진 횟수만 읽고 끝난다.
        var fetches = 0
        val waits = mutableListOf<Long>()
        pollTurnAffinity(5, fetch = { fetches++; update(4) }, onUpdate = {}, sleep = { waits += it })
        assertEquals(TURN_AFFINITY_POLL_DELAYS_MS.size, fetches)
        assertEquals(TURN_AFFINITY_POLL_DELAYS_MS, waits)
    }

    @Test fun keepsPollingPastMissingSnapshotsAndErrors() = runBlocking {
        val answers = ArrayDeque<() -> AffinityUpdate?>(listOf({ null }, { error("network") }, { update(1) }))
        val seen = mutableListOf<Int>()
        pollTurnAffinity(1, fetch = { answers.removeFirst()() }, onUpdate = { seen += it.turnNo }, sleep = {})
        assertEquals(listOf(1), seen)
    }
}
