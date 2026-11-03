package com.dokilabs.android.billing

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import com.android.billingclient.api.BillingClient
import com.android.billingclient.api.ProductDetails
import com.dokilabs.android.data.LocaleStore
import com.dokilabs.android.network.DokiRepository
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.launch

private fun Context.subscriptionActivity(): Activity? = when (this) {
    is Activity -> this
    is ContextWrapper -> baseContext.subscriptionActivity()
    else -> null
}

/** 서버의 판매 허용 목록과 현재 Play 가격이 모두 확인된 상품만 구매 가능하다. */
@Composable
fun SubscriptionPurchaseSheet(repository: DokiRepository, onGranted: () -> Unit, onDismiss: () -> Unit, onCredits: (() -> Unit)? = null) {
    fun t(ko: String, en: String) = LocaleStore.text(ko, en)
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var catalog by remember { mutableStateOf<SubscriptionCatalog?>(null) }
    var status by remember { mutableStateOf<SubscriptionStatus?>(null) }
    var products by remember { mutableStateOf<Map<String, ProductDetails>>(emptyMap()) }
    var quotes by remember { mutableStateOf<List<CreditPriceQuote>>(emptyList()) }
    var busy by remember { mutableStateOf(true) }
    var message by remember { mutableStateOf<String?>(null) }
    var purchaseTerms by remember { mutableStateOf<com.dokilabs.android.data.TermsDocument?>(null) }
    var termsAccepted by remember { mutableStateOf(false) }
    var terms by remember { mutableStateOf<String?>(null) }
    var attempt by remember { mutableIntStateOf(0) }
    LaunchedEffect(attempt) {
        busy = true
        try {
            PlayBillingManager.init(context)
            catalog = repository.loadSubscriptionCatalog()
            status = repository.loadSubscriptionStatus()
            purchaseTerms = repository.loadTerms().singleOrNull { it.key == "subscription_terms" && it.id != null }
            termsAccepted = false
            products = PlayBillingManager.queryProducts(catalog!!.plans.map { it.productId }, BillingClient.ProductType.SUBS)
            // 비교 가격은 일부 상품만 조회됐을 때 표시하지 않는다. 가장 싼 상품이 누락될 수 있다.
            quotes = try {
                val packages = repository.loadCreditPackages().filter { !it.storeProductId.isNullOrBlank() }
                val creditProducts = PlayBillingManager.queryProducts(packages.mapNotNull { it.storeProductId })
                val allQuotes = packages.mapNotNull { pkg -> creditProducts[pkg.storeProductId]?.oneTimePurchaseOfferDetails?.let {
                    CreditPriceQuote(pkg.credits, it.priceAmountMicros, it.priceCurrencyCode)
                } }
                if (allQuotes.size == packages.size) allQuotes else emptyList()
            } catch (cancelled: CancellationException) { throw cancelled }
            catch (_: Exception) { emptyList() }
        } catch (cancelled: CancellationException) { throw cancelled }
        catch (_: Exception) { message = t("구독 정보를 확인하지 못했어요. 다시 시도해 주세요.", "Couldn't load subscriptions. Please retry.") }
        finally { busy = false }
    }
    LaunchedEffect(Unit) {
        PlayBillingManager.subscriptionEvents.collect { event ->
            busy = false
            message = when (event) {
                is BillingEvent.Granted -> {
                    onGranted()
                    attempt++
                    t("구독 결제를 확인했어요.", "Subscription purchase verified.")
                }
                BillingEvent.Pending -> t("결제가 대기 중이에요. 완료 후 혜택이 적용돼요.", "Payment is pending. Benefits start after confirmation.")
                BillingEvent.Cancelled -> null
                BillingEvent.VerifyFailed -> t("결제 확인을 마치지 못했어요. 다시 결제하지 말고 구매 복원을 눌러 주세요.", "Verification is incomplete. Use Restore purchases instead of paying again.")
                BillingEvent.Failed -> t("결제창을 열지 못했어요. 다시 시도해 주세요.", "Couldn't open checkout. Please retry.")
            }
        }
    }
    val availableOffers = catalog?.plans.orEmpty().mapNotNull { plan ->
        val product = products[plan.productId] ?: return@mapNotNull null
        val base = product.subscriptionOfferDetails?.singleOrNull { it.basePlanId == plan.basePlanId && it.offerId == null } ?: return@mapNotNull null
        val phase = base.pricingPhases.pricingPhaseList.singleOrNull {
            it.billingPeriod == "P1M" && it.recurrenceMode == ProductDetails.RecurrenceMode.INFINITE_RECURRING
        } ?: return@mapNotNull null
        if (base.pricingPhases.pricingPhaseList.size != 1) return@mapNotNull null
        // 구독 중이면 상위 플랜으로 바꾸는 결제만 준비된다.
        val held = catalog?.plans?.firstOrNull { it.productId == status?.planCode }
        val buyable = status?.active == false || (status?.active == true && held != null && isUpgrade(held, plan))
        SubscriptionOffer(plan, phase.formattedPrice, phase.priceAmountMicros, phase.priceCurrencyCode, buyable && purchaseTerms?.id != null && termsAccepted)
    }
    SubscriptionSheet(
        onCredits = onCredits,
        offers = availableOffers, creditQuotes = quotes,
        messageCredits = catalog?.messageCredits ?: 0, callMinuteCredits = catalog?.callMinuteCredits ?: 0,
        busy = busy, status = status, termsAvailable = purchaseTerms?.id != null, termsAccepted = termsAccepted,
        onTermsAccepted = { termsAccepted = it },
        onPurchase = { offer ->
            val activity = context.subscriptionActivity()
            val product = products[offer.plan.productId]
            val token = product?.subscriptionOfferDetails?.singleOrNull { it.basePlanId == offer.plan.basePlanId && it.offerId == null }?.offerToken
            if (activity != null && product != null && token != null && !busy && termsAccepted && purchaseTerms?.id != null) {
                busy = true
                scope.launch {
                    try {
                        if (!PlayBillingManager.launchSubscription(activity, product, token, requireNotNull(purchaseTerms?.id))) {
                            busy = false
                            message = t("결제창을 열지 못했어요. 이미 구독 중이면 구매 복원을 눌러 주세요.", "Couldn't open checkout. If already subscribed, restore purchases.")
                        }
                    } catch (cancelled: CancellationException) { throw cancelled }
                    catch (_: Exception) {
                        busy = false
                        message = t("구매 가능 여부를 확인하지 못했어요. 새로고침 후 다시 시도해 주세요.", "Couldn't confirm purchase eligibility. Refresh and retry.")
                    }
                }
            }
        },
        onRestore = {
            busy = true
            scope.launch {
                try { PlayBillingManager.recoverSubscriptions(); attempt++ }
                catch (cancelled: CancellationException) { throw cancelled }
                catch (_: Exception) { message = t("구매 복원에 실패했어요. 다시 시도해 주세요.", "Restore failed. Please retry.") }
                finally { busy = false }
            }
        },
        onManage = {
            try { context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("https://play.google.com/store/account/subscriptions?package=${context.packageName}"))) }
            catch (_: Exception) { message = t("Google Play 앱에서 결제 및 정기 결제 메뉴를 열어 주세요.", "Open Payments and subscriptions in Google Play.") }
        },
        onTerms = { scope.launch {
            val documents = repository.loadTerms().filter { it.key in setOf("payment_terms", "subscription_terms") }
            terms = documents.joinToString("\n\n") { it.title + "\n\n" + it.body }.ifBlank {
                t("약관을 불러오지 못했어요. 연결 상태를 확인해 주세요.", "Couldn't load terms. Check your connection.")
            }
        } },
        onDismiss = onDismiss,
    )
    message?.let { text -> AlertDialog(onDismissRequest = { message = null }, text = { Text(text) },
        confirmButton = { TextButton(onClick = { message = null; attempt++ }) { Text(t("새로고침", "Refresh")) } },
        dismissButton = { TextButton(onClick = { message = null }) { Text(t("닫기", "Close")) } }) }
    terms?.let { text -> AlertDialog(onDismissRequest = { terms = null },
        text = { Text(text, modifier = Modifier.heightIn(max = 420.dp).verticalScroll(rememberScrollState())) },
        confirmButton = { TextButton(onClick = { terms = null }) { Text(t("닫기", "Close")) } }) }
}
