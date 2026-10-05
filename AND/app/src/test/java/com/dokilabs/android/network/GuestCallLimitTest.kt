package com.dokilabs.android.network

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class GuestCallLimitTest {
    @Test fun readsLimitFromGuestLimitBody() {
        val message = """HTTP 403: {"detail":{"code":"GUEST_CALL_LIMIT_REACHED","limit":5,"message":"..."}}"""
        assertEquals(5, guestCallLimitFrom(message))
    }

    @Test fun defaultsToThreeWhenLimitMissing() {
        assertEquals(3, guestCallLimitFrom("""HTTP 403: {"detail":{"code":"GUEST_CALL_LIMIT_REACHED"}}"""))
    }

    @Test fun ignoresOtherForbiddenCodes() {
        assertNull(guestCallLimitFrom("""HTTP 403: {"detail":{"code":"ADULT_REQUIRED"}}"""))
        // detail 이 문자열인 FastAPI 기본 모양.
        assertNull(guestCallLimitFrom("""HTTP 403: {"detail":"Forbidden"}"""))
    }

    @Test fun ignoresOtherStatusesAndJunk() {
        assertNull(guestCallLimitFrom("""HTTP 429: {"detail":{"code":"GUEST_CALL_LIMIT_REACHED","limit":3}}"""))
        assertNull(guestCallLimitFrom("HTTP 403: <html>bad gateway</html>"))
        assertNull(guestCallLimitFrom("timeout"))
        assertNull(guestCallLimitFrom(null))
    }

    @Test fun toleratesMultilineBody() {
        val message = "HTTP 403: {\n  \"detail\": {\n    \"code\": \"GUEST_CALL_LIMIT_REACHED\",\n    \"limit\": 2\n  }\n}"
        assertEquals(2, guestCallLimitFrom(message))
    }
}
