package com.dokilabs.android.media

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class CallPrefetchQueueTest {
    @Test
    fun `통화 화면이 붙이는 줄은 연결 화면이 받는 중이거나 남긴 URL 을 다시 넣지 않는다`() {
        val queue = CallPrefetchQueue()
        queue.append(listOf("greet", "idle", "speak"))
        assertEquals("greet", queue.take())

        queue.append(listOf("greet", "idle", "emotion"))

        assertEquals(listOf("idle", "speak", "emotion"), queue.snapshot)
    }

    @Test
    fun `연결 화면은 고른 단계 것을 맨 앞으로 당기고 나머지는 뒤에 남긴다`() {
        val queue = CallPrefetchQueue()
        queue.append(listOf("greet", "idle", "speak", "action", "emotion"))

        queue.prioritize(listOf("idle", "greet"))

        assertEquals(listOf("idle", "greet", "speak", "action", "emotion"), queue.snapshot)
    }

    @Test
    fun `선택된 반응 영상이 현재 배경 다운로드보다 먼저 온다`() {
        val queue = CallPrefetchQueue()
        queue.append(listOf("idle", "background", "emotion", "other"))
        queue.take()

        queue.deferCurrent()
        queue.prioritize(listOf("emotion"))

        assertEquals(listOf("emotion", "background", "other", "idle"), queue.snapshot)
        assertEquals("emotion", queue.take())
    }

    @Test
    fun `기다리던 URL 이 다 받아지면 settled`() {
        val queue = CallPrefetchQueue()
        queue.append(listOf("greet", "idle", "other"))
        assertFalse(queue.settled(listOf("greet", "idle")))

        queue.finish(queue.take()!!)
        assertFalse(queue.settled(listOf("greet", "idle")))
        queue.finish(queue.take()!!)

        assertTrue(queue.settled(listOf("greet", "idle")))
        assertEquals(listOf("other"), queue.snapshot)
    }

    @Test
    fun `취소하면 줄이 비고 기다리던 쪽도 풀린다`() {
        val queue = CallPrefetchQueue()
        queue.append(listOf("greet", "idle"))
        queue.take()

        queue.clear()

        assertTrue(queue.settled(listOf("greet", "idle")))
        assertNull(queue.take())
    }

    @Test
    fun `단계를 갈아입으면 줄을 새 단계 것으로 바꾼다`() {
        val queue = CallPrefetchQueue()
        queue.append(listOf("s1-idle", "s1-speak"))

        queue.replace(listOf("s2-idle", "s2-speak"))

        assertEquals(listOf("s2-idle", "s2-speak"), queue.snapshot)
    }
}
