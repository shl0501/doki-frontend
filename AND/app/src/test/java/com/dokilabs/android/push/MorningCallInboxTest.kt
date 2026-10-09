package com.dokilabs.android.push

import org.junit.After
import org.junit.Assert.*
import org.junit.Test
import java.time.Instant

class MorningCallInboxTest {
    private fun payload(id: Long) = MorningCallPayload(id, "7", Instant.now().plusSeconds(120))

    @After fun reset() { MorningCallInbox.clear() }

    @Test fun answeredOnLockScreenAutoAcceptsOnlyOnce() {
        MorningCallInbox.open(payload(1), answer = true)
        assertEquals(1L, MorningCallInbox.pending.value?.occurrenceId)
        assertTrue(MorningCallInbox.takeAnswer(1))
        assertFalse(MorningCallInbox.takeAnswer(1))
    }

    @Test fun plainOpenDoesNotAutoAccept() {
        MorningCallInbox.open(payload(2))
        assertFalse(MorningCallInbox.takeAnswer(2))
    }

    @Test fun finishClosesLockScreenAndBlocksReopen() {
        MorningCallInbox.open(payload(3), answer = true)
        MorningCallInbox.finish(3)
        assertEquals(3L, MorningCallInbox.finished.value)
        assertNull(MorningCallInbox.pending.value)
        assertFalse(MorningCallInbox.takeAnswer(3))
        MorningCallInbox.open(payload(3), answer = true)
        assertNull(MorningCallInbox.pending.value)
    }
}
