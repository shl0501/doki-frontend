package com.dokilabs.android.observation

/** 한 번의 분석에서 나온 관찰 항목 하나(iOS `ObservationItem`). 열쇠는 추적기 내부 열쇠다. */
class ObservationItem(
    val internalKey: String,
    /** 그 상태가 이어진 시간(초). 사건은 0. */
    val duration: Double,
    val observedAtMs: Long,
    val event: Boolean = false,
    val detail: TrackerDetail = TrackerDetail(),
)

/**
 * 지난 사용자 턴 이후 본 것을 모아 두었다가 다음 턴을 보낼 때 꺼낸다(iOS `ObservationBuffer` 와 같은 규칙).
 *
 * - 같은 열쇠가 [CONTINUITY_GAP_MS] 안쪽으로 이어지면 한 번의 일로 합친다(가장 최근 시각, 가장 긴 지속).
 * - [MAX_AGE_MS] 보다 오래전에 마지막으로 본 것은 버린다.
 * - 사건은 한 번만 보낸다. 상태는 턴 시점에 아직 켜져 있으면 다시 싣고(`repeat`), 끝난 뒤 한 번 보냈으면 다시 싣지 않는다.
 *
 * 열쇠와 시간만 담는다. 사진·좌표는 들어오지 않는다.
 */
class ObservationBuffer {
    class Drained(val item: ObservationItem, val agoSeconds: Double, val repeated: Boolean)

    private class Entry(var item: ObservationItem, val occurrence: Int, var lastSeenMs: Long)
    private class Sent(val occurrence: Int, val whileOn: Boolean)

    private val entries = HashMap<String, Entry>()
    private val sent = HashMap<String, Sent>()
    private var nextOccurrence = 0

    fun ingest(item: ObservationItem) {
        if (item.internalKey.isEmpty()) return
        val entry = entries[item.internalKey]
        if (entry != null && item.observedAtMs - entry.lastSeenMs <= CONTINUITY_GAP_MS) {
            val count = listOfNotNull(entry.item.detail.count, item.detail.count).maxOrNull()
            val detail = item.detail.copy(count = count)
            entry.item = ObservationItem(
                internalKey = item.internalKey,
                duration = maxOf(entry.item.duration, item.duration),
                observedAtMs = maxOf(entry.item.observedAtMs, item.observedAtMs),
                event = item.event,
                detail = detail,
            )
            entry.lastSeenMs = maxOf(entry.lastSeenMs, item.observedAtMs)
        } else {
            nextOccurrence += 1
            entries[item.internalKey] = Entry(item, nextOccurrence, item.observedAtMs)
        }
    }

    /** 이번 턴에 실을 후보. 가장 최근 것이 앞. */
    fun drainForTurn(nowMs: Long): List<Drained> {
        val out = ArrayList<Drained>()
        val iterator = entries.entries.iterator()
        while (iterator.hasNext()) {
            val (key, entry) = iterator.next()
            val agoMs = maxOf(0L, nowMs - entry.lastSeenMs)
            if (agoMs > MAX_AGE_MS) {
                iterator.remove()
                sent.remove(key)
                continue
            }
            val stillOn = agoMs <= STILL_ON_TOLERANCE_MS
            val previous = sent[key]?.takeIf { it.occurrence == entry.occurrence }
            if (entry.item.event) {
                if (previous != null) continue
                out += Drained(entry.item, agoMs / 1000.0, repeated = false)
                sent[key] = Sent(entry.occurrence, whileOn = false)
            } else {
                if (previous != null && !previous.whileOn) continue
                out += Drained(entry.item, agoMs / 1000.0, repeated = previous != null && stillOn)
                sent[key] = Sent(entry.occurrence, stillOn)
            }
        }
        return out.sortedWith(compareBy<Drained> { it.agoSeconds }.thenBy { it.item.internalKey })
    }

    fun reset() {
        entries.clear()
        sent.clear()
    }

    /** 꺼내지 않고 들여다본다(캐릭터가 먼저 반응할 행동을 고를 때). 보낸 표시를 남기지 않는다. */
    fun peek(nowMs: Long): List<Drained> = entries.values
        .map { Drained(it.item, maxOf(0L, nowMs - it.lastSeenMs) / 1000.0, repeated = false) }
        .filter { it.agoSeconds * 1000 <= MAX_AGE_MS }
        .sortedBy { it.agoSeconds }

    companion object {
        const val MAX_AGE_MS = 20_000L
        const val CONTINUITY_GAP_MS = 1_500L
        const val STILL_ON_TOLERANCE_MS = 1_000L
    }
}
