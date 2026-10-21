package com.dokilabs.android.data

import com.dokilabs.android.data.InAppUpdatePolicy.PROMPT_INTERVAL_MS
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Play 인앱 업데이트: 강제/유연 결정과 "새 버전당 하루 한 번" 규칙. */
class InAppUpdatePolicyTest {
    private val now = 1_800_000_000_000L

    private fun decide(
        forceRequired: Boolean = false,
        updateAvailable: Boolean = true,
        immediateAllowed: Boolean = true,
        flexibleAllowed: Boolean = true,
        flexibleEnabled: Boolean = true,
        available: Int = 40,
        lastVersion: Int? = null,
        lastAt: Long = 0L,
    ) = InAppUpdatePolicy.decide(
        forceRequired, updateAvailable, immediateAllowed, flexibleAllowed, flexibleEnabled,
        available, lastVersion, lastAt, now,
    )

    @Test fun `업데이트가 없으면 아무것도 안 한다`() {
        assertEquals(InAppUpdateAction.None, decide(updateAvailable = false))
        assertEquals(InAppUpdateAction.None, decide(forceRequired = true, updateAvailable = false))
    }

    @Test fun `강제 조건이면 IMMEDIATE, 허용 안 되면 강제 화면에 맡긴다`() {
        assertEquals(InAppUpdateAction.Immediate, decide(forceRequired = true))
        assertEquals(InAppUpdateAction.None, decide(forceRequired = true, immediateAllowed = false))
    }

    @Test fun `강제 조건은 스위치와 하루 한 번 규칙을 무시한다`() {
        assertEquals(
            InAppUpdateAction.Immediate,
            decide(forceRequired = true, flexibleEnabled = false, lastVersion = 40, lastAt = now - 1),
        )
    }

    @Test fun `강제 아니면 FLEXIBLE`() {
        assertEquals(InAppUpdateAction.Flexible, decide())
    }

    @Test fun `강제 아니면 IMMEDIATE 로 올리지 않는다`() {
        assertEquals(InAppUpdateAction.None, decide(flexibleAllowed = false))
    }

    @Test fun `서버 스위치를 끄면 유연 안내를 멈춘다`() {
        assertEquals(InAppUpdateAction.None, decide(flexibleEnabled = false))
    }

    @Test fun `같은 버전은 하루에 한 번만 묻는다`() {
        assertEquals(InAppUpdateAction.None, decide(lastVersion = 40, lastAt = now - 60_000))
        assertEquals(InAppUpdateAction.None, decide(lastVersion = 40, lastAt = now - PROMPT_INTERVAL_MS + 1))
        assertEquals(InAppUpdateAction.Flexible, decide(lastVersion = 40, lastAt = now - PROMPT_INTERVAL_MS))
    }

    @Test fun `더 새 버전이 올라오면 바로 다시 묻는다`() {
        assertEquals(InAppUpdateAction.Flexible, decide(available = 41, lastVersion = 40, lastAt = now - 60_000))
    }

    @Test fun `시계가 뒤로 가면 막아 두지 않는다`() {
        assertTrue(InAppUpdatePolicy.shouldPromptFlexible(40, 40, now + 60_000, now))
    }

    @Test fun `처음이면 묻는다`() {
        assertTrue(InAppUpdatePolicy.shouldPromptFlexible(40, null, 0L, now))
    }

    @Test fun `진행 중인 IMMEDIATE 만 이어 띄운다`() {
        assertTrue(InAppUpdatePolicy.shouldResumeImmediate(true, immediateStarted = true, forceRequired = false))
        assertTrue(InAppUpdatePolicy.shouldResumeImmediate(true, immediateStarted = false, forceRequired = true))
        assertFalse(InAppUpdatePolicy.shouldResumeImmediate(true, immediateStarted = false, forceRequired = false))
        assertFalse(InAppUpdatePolicy.shouldResumeImmediate(false, immediateStarted = true, forceRequired = true))
    }
}
