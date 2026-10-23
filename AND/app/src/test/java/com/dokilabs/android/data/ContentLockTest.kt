package com.dokilabs.android.data

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class ContentLockTest {
    private fun character(id: String, locked: Boolean = false, reason: String? = null) =
        DokiCharacter(id, "C$id", "c$id", "", "", 0, false, 0f, locked = locked, lockReason = reason)

    @Test fun readsLockReasonFromServer403() {
        assertEquals(
            ContentLock.IDENTITY,
            ContentLock.reasonFromFailure("""HTTP 403: {"detail":{"code":"IDENTITY_VERIFICATION_REQUIRED","message":"x"}}"""),
        )
        assertEquals(
            ContentLock.ADULT_REQUIRED,
            ContentLock.reasonFromFailure("""HTTP 403: {"detail":{"code":"ADULT_REQUIRED"}}"""),
        )
        // 본인인증 축이 아닌 403·다른 상태·깨진 본문은 잠금이 아니다.
        assertNull(ContentLock.reasonFromFailure("""HTTP 403: {"detail":{"code":"PLATFORM_RESTRICTED"}}"""))
        assertNull(ContentLock.reasonFromFailure("""HTTP 403: {"detail":{"code":"GUEST_CALL_LIMIT_REACHED"}}"""))
        assertNull(ContentLock.reasonFromFailure("""HTTP 402: {"detail":{"code":"IDENTITY_VERIFICATION_REQUIRED"}}"""))
        assertNull(ContentLock.reasonFromFailure("HTTP 403: not json"))
        assertNull(ContentLock.reasonFromFailure(null))
    }

    @Test fun normalizesServerLockReason() {
        assertEquals(ContentLock.IDENTITY, ContentLock.normalize(" Identity_Verification_Required "))
        assertNull(ContentLock.normalize("null"))
        assertNull(ContentLock.normalize(""))
        assertNull(ContentLock.normalize(null))
    }

    @Test fun sheetOffersVerificationOnlyWhenItCanHelp() {
        assertEquals(LockSheetMode.Verify, ContentLock.sheetMode(ContentLock.IDENTITY, identityEnabled = true, isMember = true))
        assertEquals(LockSheetMode.SignInFirst, ContentLock.sheetMode(ContentLock.IDENTITY, identityEnabled = true, isMember = false))
        // 본인인증 진입점이 꺼져 있으면 버튼 없이 "아직" 안내만.
        assertEquals(LockSheetMode.NotYetAvailable, ContentLock.sheetMode(ContentLock.IDENTITY, identityEnabled = false, isMember = true))
        // 인증으로 풀리지 않는 사유(인증 결과 미성년·지역)는 인증으로 보내지 않는다.
        assertEquals(LockSheetMode.NotAllowed, ContentLock.sheetMode(ContentLock.ADULT_REQUIRED, identityEnabled = true, isMember = true))
        assertEquals(LockSheetMode.NotAllowed, ContentLock.sheetMode(ContentLock.REGION, identityEnabled = true, isMember = true))
    }

    @Test fun findsCharactersUnlockedByVerification() {
        val before = listOf(character("1"), character("2", locked = true), character("3", locked = true), character("4", locked = true))
        val after = listOf(character("1"), character("3"), character("2"), character("4", locked = true, reason = ContentLock.ADULT_REQUIRED))
        assertEquals(listOf("3", "2"), ContentLock.newlyUnlocked(before, after))
        // 열린 것이 없으면 비어 있다(토스트를 띄우지 않는다).
        assertTrue(ContentLock.newlyUnlocked(after, after).isEmpty())
    }

    @Test fun putsNewCharactersInFrontKeepingTheRestInOrder() {
        val list = listOf(character("1"), character("2"), character("3"), character("4"))
        assertEquals(listOf("2", "4", "1", "3"), ContentLock.frontNew(list, setOf("4", "2")).map { it.id })
        assertEquals(list, ContentLock.frontNew(list, emptySet()))
    }

    @Test fun lockedItemsAreDetectedFromServerFields() {
        val owner = character("1")
        val lockedShort = ShortItem(1, owner, "", "", 0, 0, audienceRating = "ADULT", lockReason = ContentLock.IDENTITY)
        assertTrue(lockedShort.adultLocked)
        // 서버가 lock_reason 을 안 보내던 시절의 모양(성인 + 재생 주소 없음)도 잠금으로 읽는다.
        assertTrue(ShortItem(2, owner, "", "", 0, 0, audienceRating = "ADULT").adultLocked)
        assertFalse(ShortItem(3, owner, "", "", 0, 0, videoUrl = "v", audienceRating = "ADULT").adultLocked)

        val post = DokiPost(1, "1", "C1", "", null, 0)
        assertFalse(post.adultLocked)
        assertTrue(post.copy(lockReason = ContentLock.IDENTITY).adultLocked)
        assertTrue(post.copy(audienceRating = "ADULT").adultLocked)
        assertFalse(post.copy(audienceRating = "ADULT", fullUrl = "https://x/y.jpg").adultLocked)
    }

    @Test fun promptsOnlyForLockFailures() {
        ContentLock.dismiss()
        assertFalse(ContentLock.promptFromFailure("HTTP 500: oops", LockSubject.Character, "2"))
        assertNull(ContentLock.pending)
        assertTrue(ContentLock.promptFromFailure("""HTTP 403: {"detail":{"code":"IDENTITY_VERIFICATION_REQUIRED"}}""", LockSubject.Character, "2"))
        assertEquals(ContentLockPrompt(LockSubject.Character, ContentLock.IDENTITY, "2"), ContentLock.pending)
        ContentLock.dismiss()
        assertNull(ContentLock.pending)
    }

    @Test
    fun overseasSelfDeclarationIgnoresIdentitySwitch() {
        // 해외는 KCP 가 아니라 "18세 이상" 확인이라 본인인증 스위치가 꺼져도 연다.
        assertEquals(LockSheetMode.Verify, ContentLock.sheetMode(ContentLock.SELF_DECLARATION, identityEnabled = false, isMember = true))
        assertEquals(LockSheetMode.SignInFirst, ContentLock.sheetMode(ContentLock.SELF_DECLARATION, identityEnabled = false, isMember = false))
    }
}
