package com.dokilabs.android.data

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class ChatPhotoUnlockTest {
    private val lockedPaid = ChatPhoto(url = null, title = "t", locked = true, unlockCost = 30, photoId = 9, previewUrl = "p")
    private fun keys(): () -> String {
        var n = 0
        return { "key-${++n}" }
    }

    @Test fun parsesLockedPhotoWithPreview() {
        val photo = chatPhotoOf(
            JSONObject("""{"message_id":1,"photo_id":9,"url":null,"preview_url":"https://cdn/p.jpg","title":"바다","locked":true,"unlock_cost":30}"""),
        )
        assertEquals(ChatPhoto(url = null, title = "바다", locked = true, unlockCost = 30, photoId = 9, previewUrl = "https://cdn/p.jpg"), photo)
    }

    @Test fun oldPayloadWithoutNewKeysStillParses() {
        val photo = chatPhotoOf(JSONObject("""{"url":"https://cdn/o.jpg","locked":false}"""))
        assertEquals("https://cdn/o.jpg", photo.url)
        assertFalse(photo.locked)
        assertNull(photo.photoId)
        assertNull(photo.previewUrl)
        assertNull(photo.unlockCost)
    }

    @Test fun confirmPolicyAsksBeforePaidUnlock() {
        val step = ConfirmBeforeUnlock.onLockTap(lockedPaid, sells = true, newKey = keys())
        assertEquals(ChatPhotoUnlockStep.Confirm(ChatPhotoUnlockRequest(9, 30, "key-1")), step)
    }

    @Test fun confirmPolicyOpensFreePhotoDirectly() {
        val step = ConfirmBeforeUnlock.onLockTap(lockedPaid.copy(unlockCost = 0), sells = true, newKey = keys())
        assertEquals(ChatPhotoUnlockStep.Unlock(ChatPhotoUnlockRequest(9, 0, "key-1")), step)
    }

    @Test fun immediatePolicyUnlocksPaidPhotoWithoutAsking() {
        val step = UnlockImmediately.onLockTap(lockedPaid, sells = true, newKey = keys())
        assertEquals(ChatPhotoUnlockStep.Unlock(ChatPhotoUnlockRequest(9, 30, "key-1")), step)
    }

    @Test fun bothPoliciesRefuseWhatCannotBeBought() {
        val cannot = listOf(
            lockedPaid to false, // 판매가 꺼졌다
            lockedPaid.copy(locked = false) to true, // 이미 열렸다
            lockedPaid.copy(photoId = null) to true, // 구버전 응답 — 무엇을 열지 모른다
            lockedPaid.copy(unlockCost = null) to true, // 가격을 모른다
        )
        for (policy in listOf(ConfirmBeforeUnlock, UnlockImmediately)) {
            for ((photo, sells) in cannot) {
                assertEquals("$policy $photo sells=$sells", ChatPhotoUnlockStep.Unavailable, policy.onLockTap(photo, sells, keys()))
            }
        }
    }

    @Test fun everyTapGetsANewKey() {
        for (policy in listOf(ConfirmBeforeUnlock, UnlockImmediately)) {
            val first = requestOf(policy.onLockTap(lockedPaid, sells = true))
            val second = requestOf(policy.onLockTap(lockedPaid, sells = true))
            assertNotEquals(first.idempotencyKey, second.idempotencyKey)
            // 서버 Idempotency-Key 는 8~64자다.
            assertTrue(first.idempotencyKey.length in 8..64)
        }
    }

    private fun requestOf(step: ChatPhotoUnlockStep): ChatPhotoUnlockRequest = when (step) {
        is ChatPhotoUnlockStep.Confirm -> step.request
        is ChatPhotoUnlockStep.Unlock -> step.request
        ChatPhotoUnlockStep.Unavailable -> error("열 수 있어야 한다")
    }
}
