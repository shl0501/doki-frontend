package com.dokilabs.android.data

import java.time.ZoneId
import org.junit.Assert.*
import org.junit.Test

class CreditHistoryDisplayTest {
    @Test fun ledgerTypesAreTranslatedForEverySupportedLocale() {
        val locales = listOf("ko-KR", "en-US", "ja-JP", "hi-IN", "es-ES")
        for (locale in locales) {
            for ((type, amount) in listOf("충전" to 110, "사용" to -10, "환불" to -110, "만료" to -5)) {
                val label = CreditHistoryDisplay.label(type, amount, locale)
                assertTrue(label.isNotBlank())
                assertNotEquals(type, label)
                if (locale != "ko-KR") assertFalse(label.any { it in '\uAC00'..'\uD7A3' })
            }
        }
        assertEquals("Compra de créditos", CreditHistoryDisplay.label("충전", 110, "es-ES"))
        assertEquals("Credit refund", CreditHistoryDisplay.label("REFUND", -110, "en-US"))
    }

    @Test fun unknownTypesUseLocalizedAmountDirectionInsteadOfRawServerText() {
        assertEquals("Credits used", CreditHistoryDisplay.label("알 수 없는 내부 값", -1, "en-US"))
        assertEquals("Credit purchase", CreditHistoryDisplay.label(null, 110, "en-US"))
    }

    @Test fun timestampsRespectTimezoneAndDropProtocolDetails() {
        val utc = ZoneId.of("UTC")
        val la = ZoneId.of("America/Los_Angeles")
        val raw = "2026-10-15T00:30:12.123456Z"
        val us = CreditHistoryDisplay.dateTime(raw, "en-US", utc)
        val local = CreditHistoryDisplay.dateTime(raw, "en-US", la)
        assertTrue(us.contains("Oct 15, 2026"))
        assertTrue(local.contains("Oct 14, 2026"))
        assertFalse(us.contains(".123456"))
        assertFalse(us.contains("T00"))
        assertFalse(us.contains("Z"))
        assertEquals(us, CreditHistoryDisplay.dateTime("2026-10-15T09:30:12.123456+09:00", "en-US", utc))
        assertEquals(us, CreditHistoryDisplay.dateTime("2026-10-15T00:30:12.123456", "en-US", utc))
    }

    @Test fun datesUseSelectedLocaleAndKeepDateOnlyExpiryStable() {
        val raw = "2026-10-15T00:30:12.123456Z"
        for (locale in listOf("ko-KR", "en-US", "ja-JP", "hi-IN", "es-ES")) {
            assertFalse(CreditHistoryDisplay.dateTime(raw, locale).contains(".123456"))
        }
        assertNotEquals(CreditHistoryDisplay.dateTime(raw, "en-US"), CreditHistoryDisplay.dateTime(raw, "es-ES"))
        assertEquals("Oct 15, 2026", CreditHistoryDisplay.date("2026-10-15", "en-US", ZoneId.of("America/Los_Angeles")))
        assertEquals("Oct 14, 2026", CreditHistoryDisplay.date(raw, "en-US", ZoneId.of("America/Los_Angeles")))
        assertEquals("Fecha no disponible", CreditHistoryDisplay.dateTime("not-a-date", "es-ES"))
    }
}
