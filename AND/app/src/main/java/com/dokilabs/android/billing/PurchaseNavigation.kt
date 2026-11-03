package com.dokilabs.android.billing

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ChatBubbleOutline
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.filled.Videocam
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.draw.clip
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.dokilabs.android.data.LocaleStore
import com.dokilabs.android.data.RemoteConfig
import com.dokilabs.android.ui.DokiColors

// 서버 문구표(ui.copy)에 있으면 그 글자가 이긴다 — 재심사 없이 문구를 바꾼다.
private fun purchaseText(ko: String, en: String, ja: String, hi: String, es: String) = RemoteConfig.current.copy(ko, LocaleStore.language()) ?: when (LocaleStore.language()) {
    "ko" -> ko
    "ja" -> ja
    "hi" -> hi
    "es" -> es
    else -> en
}

/**
 * MY 의 월 구독 입구. 크레딧 칩 바로 아래, 출석 체크 위에 선다(2026-11-04 개편).
 * 다른 MY 카드와 같은 모양이되 분홍 바탕·테두리와 오른쪽 버튼으로 눈에 띄게 한다.
 */
@Composable
fun SubscriptionEntryBanner(onClick: () -> Unit) {
    val shape = RoundedCornerShape(18.dp)
    Row(
        Modifier.fillMaxWidth().clip(shape)
            .background(DokiColors.RomancePinkSoft)
            .border(1.5.dp, DokiColors.RomancePink, shape)
            .clickable(onClick = onClick).padding(16.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Box(Modifier.size(44.dp).clip(CircleShape).background(DokiColors.RomancePink), contentAlignment = Alignment.Center) {
            Icon(Icons.Default.Favorite, contentDescription = null, tint = Color.White, modifier = Modifier.size(22.dp))
        }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
            Text(purchaseText("PING 월 구독", "PING monthly subscription", "PING 月額プラン", "PING मासिक सदस्यता", "Suscripción mensual PING"),
                color = DokiColors.PrimaryText, fontSize = 16.sp, fontWeight = FontWeight.Bold)
            Text(purchaseText("매일 무료 문자·여자친구 통화 + 매월 크레딧", "Free daily texts and calls + monthly credits", "毎日の無料チャット・通話＋毎月のクレジット", "रोज़ मुफ़्त मैसेज और कॉल + हर महीने क्रेडिट", "Mensajes y llamadas gratis cada día + créditos mensuales"),
                color = DokiColors.SecondaryText, fontSize = 12.sp)
        }
        Text(purchaseText("구독 보기", "See plans", "プランを見る", "प्लान देखें", "Ver planes"), color = Color.White, fontSize = 13.sp, fontWeight = FontWeight.Bold,
            modifier = Modifier.clip(CircleShape).background(DokiColors.RomancePink).padding(horizontal = 14.dp, vertical = 9.dp))
    }
}

/**
 * 구독 중인 사람의 MY 카드: 오늘 남은 무료 문자·통화. 입구 배너 자리에 대신 선다.
 * 총량을 모르면(옛 서버) 남은 양만 보여 준다.
 */
@Composable
fun SubscriptionTodayCard(status: SubscriptionStatus, planTitle: String?, onClick: () -> Unit) {
    val shape = RoundedCornerShape(18.dp)
    Column(
        Modifier.fillMaxWidth().clip(shape).background(DokiColors.Surface).border(1.dp, DokiColors.Border, shape)
            .clickable(onClick = onClick).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Icon(Icons.Default.Favorite, contentDescription = null, tint = DokiColors.RomancePink, modifier = Modifier.size(18.dp))
            Text(purchaseText("오늘의 무료", "Today's free", "今日の無料分", "आज का मुफ़्त", "Gratis de hoy"),
                color = DokiColors.PrimaryText, fontSize = 15.sp, fontWeight = FontWeight.Bold)
            planTitle?.let {
                Text(it, color = DokiColors.RomancePinkAction, fontSize = 11.sp, fontWeight = FontWeight.Bold,
                    modifier = Modifier.clip(CircleShape).background(DokiColors.RomancePinkSoft).padding(horizontal = 8.dp, vertical = 2.dp))
            }
            Spacer(Modifier.weight(1f))
            Text(purchaseText("자정에 다시 채워져요", "Refills at midnight", "深夜0時に回復", "आधी रात को फिर भरता है", "Se recarga a medianoche"),
                color = DokiColors.SecondaryText, fontSize = 12.sp)
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            AllowanceTile(
                Icons.Default.ChatBubbleOutline,
                purchaseText("문자", "Texts", "メッセージ", "मैसेज", "Mensajes"),
                status.remainingMessages.toString(),
                status.dailyMessages.takeIf { it > 0 }?.let { purchaseText("/ {n}건", "/ {n}", "/ {n}件", "/ {n}", "/ {n}").replace("{n}", it.toString()) },
                if (status.dailyMessages > 0) status.remainingMessages.toFloat() / status.dailyMessages else null,
                Modifier.weight(1f),
            )
            AllowanceTile(
                Icons.Default.Videocam,
                purchaseText("여자친구 통화", "Girlfriend calls", "彼女との通話", "गर्लफ्रेंड कॉल", "Llamadas"),
                "%d:%02d".format(status.remainingSeconds / 60, status.remainingSeconds % 60),
                status.dailySeconds.takeIf { it > 0 }?.let { purchaseText("/ {n}분", "/ {n} min", "/ {n}分", "/ {n} मिनट", "/ {n} min").replace("{n}", (it / 60).toString()) },
                if (status.dailySeconds > 0) status.remainingSeconds.toFloat() / status.dailySeconds else null,
                Modifier.weight(1f),
            )
        }
    }
}

@Composable
private fun AllowanceTile(icon: ImageVector, label: String, value: String, total: String?, fraction: Float?, modifier: Modifier) {
    val shape = RoundedCornerShape(12.dp)
    Column(modifier.clip(shape).border(1.dp, DokiColors.Border, shape).padding(horizontal = 12.dp, vertical = 10.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
            Icon(icon, contentDescription = null, tint = DokiColors.RomancePink, modifier = Modifier.size(14.dp))
            Text(label, color = DokiColors.SecondaryText, fontSize = 12.sp)
        }
        Row(verticalAlignment = Alignment.Bottom, horizontalArrangement = Arrangement.spacedBy(3.dp)) {
            Text(value, color = DokiColors.PrimaryText, fontSize = 20.sp, fontWeight = FontWeight.ExtraBold)
            total?.let { Text(it, color = DokiColors.SecondaryText, fontSize = 12.sp, modifier = Modifier.padding(bottom = 3.dp)) }
        }
        fraction?.let {
            LinearProgressIndicator(
                progress = { it.coerceIn(0f, 1f) },
                modifier = Modifier.fillMaxWidth().height(6.dp).clip(CircleShape),
                color = DokiColors.RomancePink, trackColor = DokiColors.Border,
            )
        }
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
