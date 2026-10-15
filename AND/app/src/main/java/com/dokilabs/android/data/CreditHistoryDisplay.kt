package com.dokilabs.android.data

import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.OffsetDateTime
import java.time.ZoneId
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import java.time.format.FormatStyle
import java.util.Locale

/** Presentation only: ledger values and balances remain unchanged. */
object CreditHistoryDisplay {
    fun label(type: String?, amount: Int, locale: String): String {
        val (ko, en) = when (type?.trim()?.lowercase(Locale.ROOT)) {
            "충전", "charge", "purchase" -> "크레딧 충전" to "Credit purchase"
            "사용", "spend", "usage" -> "크레딧 사용" to "Credits used"
            "환불", "refund" -> "크레딧 환불" to "Credit refund"
            "만료", "expire", "expired" -> "크레딧 만료" to "Credits expired"
            else -> if (amount >= 0) "크레딧 충전" to "Credit purchase" else "크레딧 사용" to "Credits used"
        }
        return LocaleStore.text(locale, ko, en)
    }

    fun dateTime(raw: String, locale: String, zone: ZoneId = ZoneId.systemDefault()): String {
        val instant = runCatching { Instant.parse(raw) }.getOrNull()
            ?: runCatching { OffsetDateTime.parse(raw).toInstant() }.getOrNull()
            // The API also serializes legacy UTC values without an offset.
            ?: runCatching { LocalDateTime.parse(raw).toInstant(ZoneOffset.UTC) }.getOrNull()
        return instant?.let {
            DateTimeFormatter.ofLocalizedDateTime(FormatStyle.MEDIUM, FormatStyle.SHORT)
                .withLocale(Locale.forLanguageTag(locale)).withZone(zone).format(it)
        } ?: date(raw, locale, zone)
    }

    fun date(raw: String, locale: String, zone: ZoneId = ZoneId.systemDefault()): String {
        val date = runCatching { LocalDate.parse(raw) }.getOrNull()
            ?: runCatching { OffsetDateTime.parse(raw).atZoneSameInstant(zone).toLocalDate() }.getOrNull()
            ?: runCatching { LocalDateTime.parse(raw).atOffset(ZoneOffset.UTC).atZoneSameInstant(zone).toLocalDate() }.getOrNull()
        return date?.format(DateTimeFormatter.ofLocalizedDate(FormatStyle.MEDIUM).withLocale(Locale.forLanguageTag(locale)))
            ?: LocaleStore.text(locale, "날짜 정보 없음", "Date unavailable")
    }
}
