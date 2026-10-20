package com.dokilabs.android

import com.dokilabs.android.data.RemoteConfigValues
import com.dokilabs.android.network.CreditShortfall
import com.dokilabs.android.network.insufficientCreditFrom
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

/** 채팅방 메시지 크레딧(2026-10-21) — 원격 설정 가격과 402 안내에 쓸 가격 고르기. */
class ChatCreditTest {

    private fun config(vararg pairs: Pair<String, String>) = RemoteConfigValues(mapOf(*pairs))

    @Test
    fun `메시지 가격은 원격 설정 price_chat_message_cost 다`() {
        assertEquals(10, config("price.chat_message_cost" to "10").chatMessageCost)
        assertEquals(25, config("price.chat_message_cost" to " 25 ").chatMessageCost)
    }

    @Test
    fun `가격이 없거나 틀리거나 음수면 0 이다 - 안내를 띄우지 않는다`() {
        assertEquals(0, RemoteConfigValues().chatMessageCost)
        assertEquals(0, config("price.chat_message_cost" to "").chatMessageCost)
        assertEquals(0, config("price.chat_message_cost" to "ten").chatMessageCost)
        assertEquals(0, config("price.chat_message_cost" to "-5").chatMessageCost)
        assertEquals(0, config("price.chat_message_cost" to "0").chatMessageCost)
    }

    @Test
    fun `안내 가격은 서버 402 의 필요량이 먼저다`() {
        assertEquals(10, chatMessagePrice(CreditShortfall(required = 10, available = 3), configured = 20))
    }

    @Test
    fun `402 에 필요량이 없으면 원격 설정 값을 쓴다`() {
        assertEquals(20, chatMessagePrice(CreditShortfall(required = null, available = null), configured = 20))
        assertEquals(20, chatMessagePrice(null, configured = 20))
    }

    @Test
    fun `둘 다 모르면 가격 없이 안내한다`() {
        assertNull(chatMessagePrice(CreditShortfall(required = 0, available = 0), configured = 0))
        assertNull(chatMessagePrice(null, configured = 0))
    }

    @Test
    fun `메시지 전송 402 본문을 읽는다`() {
        val body = """{"detail":{"code":"INSUFFICIENT_CREDIT","message":"크레딧이 부족합니다.","required":10,"available":4}}"""
        assertEquals(CreditShortfall(required = 10, available = 4), insufficientCreditFrom("HTTP 402: $body"))
        // 웹 글 채팅 막힘(403)·다른 402 는 크레딧 부족이 아니다.
        assertNull(insufficientCreditFrom("""HTTP 403: {"detail":{"code":"TEXT_CHAT_DISABLED"}}"""))
        assertNull(insufficientCreditFrom("""HTTP 402: {"detail":{"code":"SOMETHING_ELSE"}}"""))
    }
}
