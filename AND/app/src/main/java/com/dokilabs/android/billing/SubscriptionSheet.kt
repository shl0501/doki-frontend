package com.dokilabs.android.billing

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.dokilabs.android.data.LocaleStore
import com.dokilabs.android.ui.DokiColors
import java.util.Locale

private fun t(ko: String, en: String) = LocaleStore.text(ko, en)

/** 처음 구독하는 사람에게 먼저 보여 줄 요금제. 카드에 "첫 구독 추천"이 붙고 처음부터 골라져 있다. */
private const val FEATURED_PRODUCT = "ping_daily"

/**
 * 월 구독 시트(2026-11-04 개편). 요금제는 카드로 고르고 구매 버튼은 하나다.
 * All callbacks are supplied by the verified purchase flow; this surface never grants benefits.
 */
@OptIn(ExperimentalMaterial3Api::class, ExperimentalLayoutApi::class)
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
    var pickedId by remember { mutableStateOf<String?>(null) }
    var confirmCancel by remember { mutableStateOf(false) }
    val subscribed = status?.active == true
    // 구독 중이면 지금 플랜에서 시작하고, 상위 플랜만 고를 수 있다(하위는 해지 후 다시 구독).
    val held = offers.firstOrNull { subscribed && it.plan.productId == status?.planCode }?.plan
    fun upgrade(offer: SubscriptionOffer) = held != null && isUpgrade(held, offer.plan)
    val picked = offers.firstOrNull { it.plan.productId == pickedId }
        ?: offers.firstOrNull { it.plan == held }
        ?: offers.firstOrNull { it.plan.productId == FEATURED_PRODUCT }
        ?: offers.firstOrNull()
    ModalBottomSheet(onDismissRequest = onDismiss, sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)) {
        Column(Modifier.fillMaxWidth().navigationBarsPadding().verticalScroll(rememberScrollState()).padding(20.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
            if (onCredits != null) PurchaseTabs(subscriptionSelected = true, enabled = !busy, onCredits = onCredits, onSubscription = {})
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(t("매일 더 가까이, PING", "A little closer, every day"), style = MaterialTheme.typography.headlineMedium, fontWeight = FontWeight.ExtraBold)
                Text(t("매일 자정에 다시 채워져요 · 월 자동갱신", "Refills every midnight · Renews monthly"),
                    style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            if (busy) LinearProgressIndicator(Modifier.fillMaxWidth())
            if (status?.active == true) {
                Text(t("구독 이용 중 · 오늘 문자 {messages}건 / 통화 {minutes}분 {seconds}초 남음", "Subscribed · Today: {messages} texts / {minutes}m {seconds}s remaining").replace("{messages}", (status.remainingMessages).toString()).replace("{minutes}", (status.remainingSeconds / 60).toString()).replace("{seconds}", (status.remainingSeconds % 60).toString()))
                Text(if (status.autoRenewing) t("자동갱신 켜짐", "Auto-renewal on") else t("자동갱신 꺼짐 · 결제한 기간까지 이용 가능", "Auto-renewal off · Available through the paid period"))
            }
            if (!busy && offers.isEmpty()) Text(t("현재 구매 가능한 구독 상품이 없습니다.", "No subscriptions are currently available to purchase."))
            offers.forEach { offer ->
                PlanCard(
                    offer = offer,
                    saving = subscriptionSaving(offer, creditQuotes, messageCredits, callMinuteCredits),
                    selected = offer == picked,
                    enabled = !busy && (!subscribed || offer.plan == held || upgrade(offer)),
                    current = offer.plan == held,
                    featured = !subscribed && offer.plan.productId == FEATURED_PRODUCT,
                    onSelect = { pickedId = offer.plan.productId },
                )
            }
            if (held != null && offers.any { it.plan != held && !upgrade(it) }) {
                Text(t("하위 플랜은 해지 후 이용 기간이 끝나면 다시 구독할 수 있어요.", "To move to a smaller plan, cancel and subscribe again after your current period ends."),
                    style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            if (offers.any { subscriptionSaving(it, creditQuotes, messageCredits, callMinuteCredits) != null }) {
                Text(t("크레딧 환산가와 아끼는 비율은 30일 동안 매일 혜택을 다 쓸 때 기준이에요.", "Credit values and savings assume you use every daily benefit for 30 days."),
                    style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            if (termsAvailable) {
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Checkbox(checked = termsAccepted, onCheckedChange = onTermsAccepted, enabled = !busy)
                    TextButton(onClick = onTerms) { Text(t("월 자동갱신 및 구독·환불 약관에 동의합니다", "I agree to monthly auto-renewal and subscription/refund terms")) }
                }
            } else if (!busy) Text(t("구독 약관을 확인할 수 없어 신규 구매를 진행할 수 없습니다.", "New purchases are unavailable until subscription terms can be loaded."))
            if (picked != null) {
                Button(
                    onClick = { onPurchase(picked) },
                    enabled = picked.purchaseReady && termsAvailable && termsAccepted && !busy && (status?.active == false || upgrade(picked)),
                    modifier = Modifier.fillMaxWidth().heightIn(min = 54.dp),
                    shape = RoundedCornerShape(16.dp),
                    colors = ButtonDefaults.buttonColors(containerColor = DokiColors.RomancePink, contentColor = Color.White),
                ) {
                    Text(
                        if (subscribed && upgrade(picked)) {
                            if (picked.purchaseReady) t("{plan}로 바꾸기 · 월 {price}", "Switch to {plan} · {price}/month")
                                .replace("{plan}", picked.plan.title).replace("{price}", picked.formattedPrice)
                            else t("구독 약관 동의 필요", "Accept subscription terms")
                        }
                        else if (picked.plan == held) t("이용 중인 플랜", "Your current plan")
                        else if (subscribed) t("이미 구독 중", "Already subscribed")
                        else if (picked.purchaseReady) t("월 {price}로 구독", "Subscribe for {price}/month").replace("{price}", picked.formattedPrice)
                        else t("구독 약관 동의 필요", "Accept subscription terms"),
                        fontWeight = FontWeight.Bold, fontSize = 16.sp,
                    )
                }
                if (subscribed && upgrade(picked)) {
                    Text(t("바꾸는 즉시 새 플랜 한 달 요금이 결제되고, 새 플랜 크레딧과 무료량이 바로 적용돼요. 지금 플랜의 남은 기간은 Google Play가 새 플랜 이용 기간으로 바꿔 더해 줘요.", "You're charged the new plan's monthly price right away, and its credits and daily allowance apply immediately. Google Play converts the rest of your current plan into extra time on the new plan."),
                        style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
            Text(t("문자·통화 혜택은 한국시간 매일 00시에 초기화되며 이월되지 않습니다. 통화 시간은 크레딧으로 바꿀 수 없습니다. 스테이지 도전·유료 영상은 별도입니다. 무료 통화 시간이 끝나면 동의 후 크레딧으로 계속할 수 있습니다.", "Daily text and call quotas reset at 00:00 Korea time and do not roll over. Minutes cannot be converted into credits. Stage challenges and paid videos are separate. Continuing calls with credits requires your confirmation."), style = MaterialTheme.typography.bodySmall)
            Text(t("취소하면 다음 자동결제가 중단되고 결제한 기간까지 이용할 수 있습니다. 취소와 환불은 별개이며 환불·서비스 종료 처리는 결제 약관과 적용 법령에 따릅니다.", "Cancellation stops future renewals; access continues through the paid period. Cancellation and refunds are different. Refunds and service closure are governed by payment terms and applicable law."), style = MaterialTheme.typography.bodySmall)
            TextButton(onClick = onDismiss, modifier = Modifier.align(Alignment.CenterHorizontally)) { Text(t("지금은 넘어가기", "Not now")) }
            // 보조 링크는 맨 아래 작은 회색 글씨로 둔다(2026-11-04). 숨기지는 않는다 — 해지 길은 늘 한 번에 닿아야 한다.
            FlowRow(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.Center) {
                FooterLink(t("구매 복원", "Restore purchases"), enabled = !busy, onClick = onRestore)
                FooterLink(t("결제·환불 및 서비스 종료 약관", "Payment, refund and service closure terms"), onClick = onTerms)
                FooterLink(t("Google Play에서 구독 관리·해지", "Manage or cancel on Google Play"),
                    onClick = { if (status?.active == true) confirmCancel = true else onManage() })
            }
        }
    }
    // 해지 전에 남은 혜택을 한 번 보여 준다. 해지 버튼은 이 창에서 바로 Google Play 로 간다(단계를 더 두지 않는다).
    if (confirmCancel && status != null) {
        CancelReminderDialog(status, onKeep = { confirmCancel = false }, onCancel = { confirmCancel = false; onManage() })
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun FooterLink(label: String, enabled: Boolean = true, onClick: () -> Unit) {
    Text(label, color = DokiColors.SecondaryText, fontSize = 12.sp, textDecoration = TextDecoration.Underline,
        modifier = Modifier.clip(RoundedCornerShape(6.dp)).clickable(enabled = enabled, role = Role.Button, onClick = onClick)
            .padding(horizontal = 8.dp, vertical = 12.dp))
}

@Composable
private fun CancelReminderDialog(status: SubscriptionStatus, onKeep: () -> Unit, onCancel: () -> Unit) {
    val until = status.expiresAt?.let { raw ->
        runCatching {
            java.time.OffsetDateTime.parse(raw).toLocalDate().format(
                java.time.format.DateTimeFormatter.ofLocalizedDate(java.time.format.FormatStyle.MEDIUM)
                    .withLocale(Locale.forLanguageTag(LocaleStore.language())))
        }.getOrNull()
    }
    AlertDialog(
        onDismissRequest = onKeep,
        title = { Text(t("해지하기 전에 확인해 주세요", "Before you cancel")) },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(t("오늘 남은 무료 문자 {messages}건 · 통화 {minutes}분 {seconds}초", "Left today: {messages} texts · {minutes}m {seconds}s of calls")
                    .replace("{messages}", status.remainingMessages.toString())
                    .replace("{minutes}", (status.remainingSeconds / 60).toString())
                    .replace("{seconds}", (status.remainingSeconds % 60).toString()))
                Text(if (until != null) t("해지해도 {date}까지 그대로 쓸 수 있어요.", "Even if you cancel, you keep everything until {date}.").replace("{date}", until)
                    else t("해지해도 결제한 기간까지 그대로 쓸 수 있어요.", "Even if you cancel, you keep everything through the paid period."))
            }
        },
        confirmButton = {
            Button(onClick = onKeep, colors = ButtonDefaults.buttonColors(containerColor = DokiColors.RomancePink, contentColor = Color.White)) {
                Text(t("계속 이용하기", "Keep my plan"), fontWeight = FontWeight.Bold)
            }
        },
        dismissButton = { TextButton(onClick = onCancel) { Text(t("해지하러 가기", "Go to cancel")) } },
    )
}

/** 요금제 한 장. 고른 카드만 분홍 테두리다. 가격은 Play 현지 가격, 비교가는 크레딧 환산값이다. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun PlanCard(offer: SubscriptionOffer, saving: SubscriptionSaving?, selected: Boolean, enabled: Boolean, current: Boolean, featured: Boolean, onSelect: () -> Unit) {
    val shape = RoundedCornerShape(16.dp)
    val muted = MaterialTheme.colorScheme.onSurfaceVariant
    Column(
        Modifier
            .fillMaxWidth()
            .clip(shape)
            .background(DokiColors.Surface)
            .border(BorderStroke(if (selected) 2.dp else 1.dp, if (selected) DokiColors.RomancePink else DokiColors.Border), shape)
            .selectable(selected = selected, enabled = enabled, role = Role.RadioButton, onClick = onSelect)
            .alpha(if (enabled || current) 1f else 0.45f)
            .padding(horizontal = 14.dp, vertical = 13.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Row(verticalAlignment = Alignment.Top) {
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(offer.plan.title, color = DokiColors.PrimaryText, fontSize = 15.sp, fontWeight = FontWeight.Bold)
                    if (current) {
                        Text(t("이용 중", "Current"), color = DokiColors.RomancePinkAction, fontSize = 11.sp, fontWeight = FontWeight.Bold,
                            modifier = Modifier.clip(CircleShape).background(DokiColors.RomancePinkSoft).padding(horizontal = 8.dp, vertical = 2.dp))
                    } else if (featured) {
                        Text(t("첫 구독 추천", "Best first plan"), color = Color.White, fontSize = 11.sp, fontWeight = FontWeight.Bold,
                            modifier = Modifier.clip(CircleShape).background(DokiColors.RomancePink).padding(horizontal = 8.dp, vertical = 2.dp))
                    }
                }
                if (saving != null) {
                    val compare = formatComparisonPrice(saving.comparisonMicros, offer.currency, Locale.forLanguageTag(LocaleStore.language()))
                    val label = t("크레딧으로 쓰면 {price}", "Worth {price} in credits")
                    Text(buildAnnotatedString {
                        append(label.substringBefore("{price}"))
                        withStyle(SpanStyle(textDecoration = TextDecoration.LineThrough)) { append(compare) }
                        append(label.substringAfter("{price}", ""))
                    }, color = muted, fontSize = 12.sp)
                }
            }
            Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(2.dp)) {
                if (saving != null) {
                    Text(t("{percent}% 아낌", "Save {percent}%").replace("{percent}", saving.percent.toString()),
                        color = DokiColors.RomancePinkDark, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                }
                Text(t("월 {price}", "{price}/month").replace("{price}", offer.formattedPrice),
                    color = DokiColors.PrimaryText, fontSize = 18.sp, fontWeight = FontWeight.ExtraBold)
            }
        }
        FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            BenefitChip(t("매일 문자 {messages}건", "{messages} text messages daily").replace("{messages}", offer.plan.dailyMessages.toString()))
            BenefitChip(t("매일 여자친구 통화 {minutes}분", "{minutes} girlfriend-call minutes daily").replace("{minutes}", (offer.plan.dailyCallSeconds / 60).toString()))
            BenefitChip(t("매월 {credits}크레딧", "{credits} credits every month").replace("{credits}", offer.plan.monthlyCredits.toString()))
        }
    }
}

@Composable
private fun BenefitChip(label: String) {
    Text(label, color = DokiColors.PrimaryText, fontSize = 12.sp,
        modifier = Modifier.clip(CircleShape).background(DokiColors.Border).padding(horizontal = 10.dp, vertical = 4.dp))
}
