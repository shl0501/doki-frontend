package com.dokilabs.android.billing

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.dokilabs.android.data.LocaleStore
import com.dokilabs.android.ui.DokiColors

private fun purchaseText(ko: String, en: String, ja: String, hi: String, es: String) = when (LocaleStore.language()) {
    "ko" -> ko
    "ja" -> ja
    "hi" -> hi
    "es" -> es
    else -> en
}

/** Placed immediately after the profile credit balance, before attendance. */
@Composable
fun SubscriptionEntryBanner(onClick: () -> Unit) {
    Row(
        Modifier.fillMaxWidth().clip(RoundedCornerShape(18.dp))
            .background(Brush.linearGradient(listOf(Color(0xFFBB174F), Color(0xFF821342)))).clickable(onClick = onClick).padding(18.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(purchaseText("PING 월 구독", "PING monthly subscription", "PING 月額プラン", "PING मासिक सदस्यता", "Suscripción mensual PING"),
                color = Color.White, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
            Text(purchaseText("매일 문자·통화 혜택 + 매월 크레딧", "Daily texts and calls + monthly credits", "毎日のチャット・通話特典＋毎月のクレジット", "रोज़ मैसेज और कॉल + हर महीने क्रेडिट", "Mensajes y llamadas diarios + créditos mensuales"),
                color = Color.White, style = MaterialTheme.typography.bodyMedium)
            Text(purchaseText("구독 혜택 보기", "Explore plans", "プランを見る", "प्लान देखें", "Ver planes"), color = Color.White, style = MaterialTheme.typography.labelLarge)
        }
        Text("›", color = Color.White, style = MaterialTheme.typography.headlineSmall)
    }
}

@Composable
fun PurchaseTabs(subscriptionSelected: Boolean, enabled: Boolean = true, onCredits: () -> Unit, onSubscription: () -> Unit) {
    TabRow(selectedTabIndex = if (subscriptionSelected) 1 else 0) {
        Tab(selected = !subscriptionSelected, enabled = enabled, onClick = onCredits,
            text = { Text(purchaseText("크레딧 충전", "Credit packs", "クレジット", "क्रेडिट पैक", "Créditos")) })
        Tab(selected = subscriptionSelected, enabled = enabled, onClick = onSubscription,
            text = { Text(purchaseText("월 구독", "Monthly plans", "月額プラン", "मासिक प्लान", "Planes mensuales")) })
    }
}
