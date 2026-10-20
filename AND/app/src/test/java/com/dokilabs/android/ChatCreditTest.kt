package com.dokilabs.android

import com.dokilabs.android.network.CreditShortfall
import com.dokilabs.android.network.insufficientCreditFrom
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** 채팅방 메시지 크레딧(2026-10-21) — 메시지 전송 402 를 크레딧 부족으로 읽는다. */
class ChatCreditTest {

    @Test
    fun `메시지 전송 402 본문을 읽는다`() {
        val body = """{"detail":{"code":"INSUFFICIENT_CREDIT","message":"크레딧이 부족합니다.","required":10,"available":4}}"""
        assertEquals(CreditShortfall(required = 10, available = 4), insufficientCreditFrom("HTTP 402: $body"))
        // 웹 글 채팅 막힘(403)·다른 402 는 크레딧 부족이 아니다.
        assertNull(insufficientCreditFrom("""HTTP 403: {"detail":{"code":"TEXT_CHAT_DISABLED"}}"""))
        assertNull(insufficientCreditFrom("""HTTP 402: {"detail":{"code":"SOMETHING_ELSE"}}"""))
    }
}
