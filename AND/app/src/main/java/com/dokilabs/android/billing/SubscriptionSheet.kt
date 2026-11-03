package com.dokilabs.android.billing

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import java.util.Locale
import androidx.compose.ui.unit.dp
import com.dokilabs.android.data.LocaleStore

private fun t(ko: String, en: String) = LocaleStore.text(ko, en)

/** All callbacks are supplied by the verified purchase flow; this surface never grants benefits. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SubscriptionSheet(
    offers: List<SubscriptionOffer>,
    creditQuotes: List<CreditPriceQuote>,
    messageCredits: Int,
    callMinuteCredits: Int,
    busy: Boolean,
    status: SubscriptionStatus? = null,
    termsAvailable: Boolean = false,
    termsAccepted: Boolean = false,
    onTermsAccepted: (Boolean) -> Unit = {},
    onPurchase: (SubscriptionOffer) -> Unit,
    onRestore: () -> Unit,
    onManage: () -> Unit,
    onTerms: () -> Unit,
    onDismiss: () -> Unit,
    onCredits: (() -> Unit)? = null,
) {
    ModalBottomSheet(onDismissRequest = onDismiss, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
        Column(Modifier.fillMaxWidth().navigationBarsPadding().verticalScroll(rememberScrollState()).padding(20.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
            if (onCredits != null) PurchaseTabs(subscriptionSelected = true, enabled = !busy, onCredits = onCredits, onSubscription = {})
            Text(t("매일 더 가까이, PING", "A little closer, every day"), style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold)
            Text(t("월 자동갱신 · 언제든 다음 결제 취소", "Renews monthly · Cancel future renewals anytime"))
            if (busy) LinearProgressIndicator(Modifier.fillMaxWidth())
            if (status?.active == true) {
                Text(t("구독 이용 중 · 오늘 문자 {messages}건 / 통화 {minutes}분 {seconds}초 남음", "Subscribed · Today: {messages} texts / {minutes}m {seconds}s remaining").replace("{messages}", (status.remainingMessages).toString()).replace("{minutes}", (status.remainingSeconds / 60).toString()).replace("{seconds}", (status.remainingSeconds % 60).toString()))
                Text(if (status.autoRenewing) t("자동갱신 켜짐", "Auto-renewal on") else t("자동갱신 꺼짐 · 결제한 기간까지 이용 가능", "Auto-renewal off · Available through the paid period"))
            }
            if (!busy && offers.isEmpty()) Text(t("현재 구매 가능한 구독 상품이 없습니다.", "No subscriptions are currently available to purchase."))
            if (termsAvailable) {
                Row(Modifier.fillMaxWidth()) {
                    Checkbox(checked = termsAccepted, onCheckedChange = onTermsAccepted, enabled = !busy)
                    TextButton(onClick = onTerms) { Text(t("월 자동갱신 및 구독·환불 약관에 동의합니다", "I agree to monthly auto-renewal and subscription/refund terms")) }
                }
            } else if (!busy) Text(t("구독 약관을 확인할 수 없어 신규 구매를 진행할 수 없습니다.", "New purchases are unavailable until subscription terms can be loaded."))
            offers.forEach { offer ->
                val saving = subscriptionSaving(offer, creditQuotes, messageCredits, callMinuteCredits)
                OutlinedCard(Modifier.fillMaxWidth()) {
                    Column(Modifier.padding(18.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        Text(offer.plan.title, style = MaterialTheme.typography.titleLarge)
                        if (saving != null) {
                            Text(t("크레딧 이용 기준", "Equivalent credit usage"), style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                            Text(formatComparisonPrice(saving.comparisonMicros, offer.currency, Locale.forLanguageTag(LocaleStore.language())),
                                textDecoration = TextDecoration.LineThrough, color = MaterialTheme.colorScheme.onSurfaceVariant)
                            Text(t("최대 {percent}% 할인", "Up to {percent}% off").replace("{percent}", saving.percent.toString()),
                                color = MaterialTheme.colorScheme.primary, fontWeight = FontWeight.Bold)
                        }
                        Text(t("월 {price}", "{price} / month").replace("{price}", (offer.formattedPrice).toString()), style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold)
                        Text(t("매일 문자 {messages}건", "{messages} text messages daily").replace("{messages}", (offer.plan.dailyMessages).toString()))
                        Text(t("매일 여자친구 통화 {minutes}분", "{minutes} girlfriend-call minutes daily").replace("{minutes}", (offer.plan.dailyCallSeconds / 60).toString()))
                        Text(t("매월 결제 성공 시 {credits}크레딧", "{credits} credits per successful monthly payment").replace("{credits}", (offer.plan.monthlyCredits).toString()))
                        Button(onClick = { onPurchase(offer) }, enabled = offer.purchaseReady && termsAvailable && termsAccepted && status?.active == false && !busy, modifier = Modifier.fillMaxWidth()) {
                            Text(if (status?.active == true) t("이미 구독 중", "Already subscribed") else if (offer.purchaseReady) t("월 {price}로 구독", "Subscribe for {price}/month").replace("{price}", (offer.formattedPrice).toString()) else t("구독 약관 동의 필요", "Accept subscription terms"))
                        }
                    }
                }
            }
            Text(t("크레딧 환산가·할인율은 30일간 매일 혜택을 모두 이용하는 기준입니다.", "Credit-equivalent prices and savings assume full use of daily benefits for 30 days."), style = MaterialTheme.typography.bodySmall)
            Text(t("문자·통화 혜택은 한국시간 매일 00시에 초기화되며 이월되지 않습니다. 통화 시간은 크레딧으로 바꿀 수 없습니다. 스테이지 도전·유료 영상은 별도입니다. 무료 통화 시간이 끝나면 동의 후 크레딧으로 계속할 수 있습니다.", "Daily text and call quotas reset at 00:00 Korea time and do not roll over. Minutes cannot be converted into credits. Stage challenges and paid videos are separate. Continuing calls with credits requires your confirmation."), style = MaterialTheme.typography.bodySmall)
            Text(t("취소하면 다음 자동결제가 중단되고 결제한 기간까지 이용할 수 있습니다. 취소와 환불은 별개이며 환불·서비스 종료 처리는 결제 약관과 적용 법령에 따릅니다.", "Cancellation stops future renewals; access continues through the paid period. Cancellation and refunds are different. Refunds and service closure are governed by payment terms and applicable law."), style = MaterialTheme.typography.bodySmall)
            TextButton(onClick = onTerms) { Text(t("결제·환불 및 서비스 종료 약관", "Payment, refund and service closure terms")) }
            TextButton(onClick = onManage) { Text(t("Google Play에서 구독 관리·해지", "Manage or cancel on Google Play")) }
            TextButton(onClick = onRestore, enabled = !busy) { Text(t("구매 복원", "Restore purchases")) }
            TextButton(onClick = onDismiss) { Text(t("지금은 넘어가기", "Not now")) }
        }
    }
}
