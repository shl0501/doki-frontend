package com.dokilabs.android.billing

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Bolt
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.android.billingclient.api.ProductDetails
import com.dokilabs.android.data.LocaleStore
import com.dokilabs.android.network.DokiRepository
import com.dokilabs.android.ui.DokiColors
import kotlinx.coroutines.launch

/** 화면 문구 — 앱 언어(ko·en·ja·hi·es)를 따른다. 번역 표에 없는 새 문구라 다섯 언어를 여기서 함께 둔다. */
private fun tr(ko: String, en: String, ja: String, hi: String, es: String): String = when (LocaleStore.language()) {
    "ko" -> ko
    "ja" -> ja
    "hi" -> hi
    "es" -> es
    else -> en
}

private fun Context.findActivity(): Activity? {
    var current: Context? = this
    while (current is ContextWrapper) {
        if (current is Activity) return current
        current = current.baseContext
    }
    return null
}

private data class TopUpRow(val credits: Int, val product: ProductDetails, val price: String)

/** One purchase surface for both the existing credit packs and monthly subscriptions. */
@Composable
fun CreditTopUpSheet(
    repository: DokiRepository,
    memberId: Int?,
    onGranted: (balance: Int?) -> Unit,
    onDismiss: () -> Unit,
    initialSubscription: Boolean = false,
) {
    var subscriptionSelected by remember { mutableStateOf(initialSubscription) }
    var subscriptionAvailable by remember { mutableStateOf(initialSubscription) }
    LaunchedEffect(repository) {
        try {
            val catalog = repository.loadSubscriptionCatalog()
            subscriptionAvailable = catalog.plans.isNotEmpty() || repository.loadSubscriptionStatus().active
        } catch (cancelled: kotlinx.coroutines.CancellationException) { throw cancelled }
        catch (_: Exception) { /* Credit purchases remain available when subscription lookup fails. */ }
    }
    if (subscriptionSelected) {
        SubscriptionPurchaseSheet(repository, onGranted = { onGranted(null) }, onDismiss = onDismiss,
            onCredits = { subscriptionSelected = false })
    } else {
        CreditTopUpContent(repository, memberId, onGranted, onDismiss,
            onSubscription = if (subscriptionAvailable) ({ subscriptionSelected = true }) else null)
    }
}

/**
 * 크레딧 충전 시트. 상품 목록은 서버(`/credits/packages`)가 정하고, 가격은 **스토어가 준 현지 가격**
 * 그대로 보인다(서버 원화 가격을 쓰지 않는다). 서버가 store_product_id 를 주지 않았거나 스토어가
 * 모르는 상품은 보이지 않는다.
 *
 * [onGranted] 는 지급이 끝나면 불린다 — 부르는 쪽이 잔액을 기존 경로로 다시 읽는다.
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun CreditTopUpContent(
    repository: DokiRepository,
    memberId: Int?,
    onGranted: (balance: Int?) -> Unit,
    onDismiss: () -> Unit,
    onSubscription: (() -> Unit)?,
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var rows by remember { mutableStateOf<List<TopUpRow>?>(null) }
    var busy by remember { mutableStateOf(false) }
    var message by remember { mutableStateOf<String?>(null) }
    var loadFailed by remember { mutableStateOf(false) }
    var loadAttempt by remember { mutableStateOf(0) }

    LaunchedEffect(loadAttempt) {
        rows = null
        loadFailed = false
        try {
        PlayBillingManager.init(context)
        // 지난번에 결제만 되고 지급·소비가 안 된 구매부터 마무리한다.
        PlayBillingManager.recoverUnconsumed()
        val packages = repository.loadCreditPackages().filter { !it.storeProductId.isNullOrBlank() }
        val details = PlayBillingManager.queryProducts(packages.mapNotNull { it.storeProductId })
        rows = packages.mapNotNull { pkg ->
            val product = details[pkg.storeProductId] ?: return@mapNotNull null
            val price = product.oneTimePurchaseOfferDetails?.formattedPrice ?: return@mapNotNull null
            TopUpRow(pkg.credits, product, price)
        }
        } catch (cancelled: kotlinx.coroutines.CancellationException) { throw cancelled }
        catch (error: Exception) {
            android.util.Log.w("doki.billing", "catalogue load failed", error)
            rows = emptyList()
            loadFailed = true
        }
    }

    LaunchedEffect(Unit) {
        PlayBillingManager.events.collect { event ->
            busy = false
            message = when (event) {
                is BillingEvent.Granted -> {
                    onGranted(event.balance)
                    tr(
                        "${event.creditsGranted} 크레딧이 충전됐어요.",
                        "${event.creditsGranted} credits added.",
                        "${event.creditsGranted}クレジットをチャージしました。",
                        "${event.creditsGranted} क्रेडिट जोड़ दिए गए।", es = "${event.creditsGranted} créditos añadidos.")
                }
                BillingEvent.Pending -> tr(
                    "결제가 확인되는 중이에요. 완료되면 크레딧이 자동으로 충전돼요.",
                    "Your payment is pending. Credits will be added once it completes.",
                    "お支払いを確認中です。完了するとクレジットが自動でチャージされます。",
                    "आपका भुगतान लंबित है। पूरा होते ही क्रेडिट जुड़ जाएँगे।", es = "Tu pago está pendiente. Los créditos se añadirán cuando se complete.")
                BillingEvent.Cancelled -> tr(
                    "결제를 취소했어요.",
                    "Purchase cancelled.",
                    "購入をキャンセルしました。",
                    "खरीदारी रद्द कर दी गई।", es = "Compra cancelada.")
                BillingEvent.Failed -> tr(
                    "결제하지 못했어요. 잠시 후 다시 시도해 주세요.",
                    "Couldn't complete the purchase. Please try again.",
                    "購入できませんでした。しばらくしてからもう一度お試しください。",
                    "खरीदारी पूरी नहीं हो सकी। कृपया फिर से कोशिश करें।", es = "No se pudo completar la compra. Inténtalo de nuevo.")
                BillingEvent.VerifyFailed -> tr(
                    "결제는 완료됐지만 크레딧 지급을 확인하지 못했어요. 앱을 다시 열면 자동으로 다시 시도해요.",
                    "Payment went through but we couldn't confirm your credits yet. We'll retry automatically next time you open the app.",
                    "お支払いは完了しましたが、クレジットの付与を確認できませんでした。次にアプリを開いたときに自動で再試行します。",
                    "भुगतान हो गया, पर क्रेडिट की पुष्टि नहीं हो सकी। अगली बार ऐप खोलने पर हम अपने-आप फिर कोशिश करेंगे।", es = "El pago se realizó, pero aún no pudimos confirmar tus créditos. Lo volveremos a intentar automáticamente la próxima vez que abras la app.")
            }
        }
    }

    fun buy(row: TopUpRow) {
        val activity = context.findActivity() ?: return
        busy = true
        message = null
        scope.launch {
            if (!PlayBillingManager.launch(activity, row.product, memberId)) {
                busy = false
                message = tr(
                    "결제창을 열지 못했어요. 잠시 후 다시 시도해 주세요.",
                    "Couldn't open the payment screen. Please try again.",
                    "決済画面を開けませんでした。しばらくしてからもう一度お試しください。",
                    "भुगतान स्क्रीन नहीं खुल सकी। कृपया फिर से कोशिश करें।", es = "No se pudo abrir la pantalla de pago. Inténtalo de nuevo.")
            }
        }
    }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        containerColor = DokiColors.Background,
    ) {
        Column(
            Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).navigationBarsPadding()
                .padding(horizontal = 20.dp).padding(bottom = 16.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            if (onSubscription != null) PurchaseTabs(subscriptionSelected = false, enabled = !busy, onCredits = {}, onSubscription = onSubscription)
            Text(
                tr("크레딧 충전", "Top up credits", "クレジットをチャージ", "क्रेडिट टॉप-अप", es = "Recargar créditos"),
                color = DokiColors.PrimaryText, fontSize = 19.sp, fontWeight = FontWeight.Bold,
            )
            val current = rows
            when {
                current == null -> Box(Modifier.fillMaxWidth().height(120.dp), contentAlignment = Alignment.Center) {
                    CircularProgressIndicator(color = DokiColors.CreditOrange, strokeWidth = 2.dp, modifier = Modifier.size(24.dp))
                }
                loadFailed -> Text(
                    tr("상품을 불러오지 못했어요. 잠시 후 다시 시도해 주세요.",
                        "Couldn't load products. Please try again.",
                        "商品を読み込めませんでした。もう一度お試しください。",
                        "उत्पाद नहीं लोड हुए। कृपया फिर कोशिश करें।", es = "No se pudieron cargar los productos. Inténtalo de nuevo."),
                    color = DokiColors.SecondaryText, fontSize = 14.sp,
                    modifier = Modifier.padding(vertical = 24.dp),
                )
                current.isEmpty() -> Text(
                    tr(
                        "지금은 구매할 수 있는 상품이 없어요. 잠시 후 다시 시도해 주세요.",
                        "No packages are available right now. Please try again later.",
                        "現在購入できる商品がありません。しばらくしてからもう一度お試しください。",
                        "अभी कोई पैकेज उपलब्ध नहीं है। कृपया बाद में फिर कोशिश करें।", es = "No hay paquetes disponibles por ahora. Inténtalo más tarde."),
                    color = DokiColors.SecondaryText, fontSize = 14.sp,
                    modifier = Modifier.padding(vertical = 24.dp),
                )
                else -> current.forEach { row -> TopUpRowView(row, enabled = !busy) { buy(row) } }
            }
            if (current != null && current.isEmpty()) {
                TextButton(enabled = !busy, onClick = { loadAttempt += 1 }) {
                    Text(tr("다시 시도", "Try again", "再試行", "फिर कोशिश करें", es = "Reintentar"))
                }
            }
            if (busy) {
                Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
                    CircularProgressIndicator(color = DokiColors.CreditOrange, strokeWidth = 2.dp, modifier = Modifier.size(20.dp))
                }
            }
            message?.let {
                Text(it, color = DokiColors.SecondaryText, fontSize = 13.sp, textAlign = TextAlign.Center, modifier = Modifier.fillMaxWidth())
            }
            TextButton(onClick = onDismiss, modifier = Modifier.align(Alignment.CenterHorizontally)) {
                Text(tr("닫기", "Close", "閉じる", "बंद करें", es = "Cerrar"), color = DokiColors.SecondaryText, fontSize = 14.sp)
            }
        }
    }
}

@Composable
private fun TopUpRowView(row: TopUpRow, enabled: Boolean, onClick: () -> Unit) {
    Row(
        Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(16.dp))
            .clickable(enabled = enabled, onClick = onClick)
            .background(DokiColors.Surface)
            .border(1.dp, DokiColors.Border, RoundedCornerShape(16.dp))
            .padding(horizontal = 16.dp, vertical = 14.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Icon(Icons.Default.Bolt, null, tint = DokiColors.CreditOrange, modifier = Modifier.size(18.dp))
        Spacer(Modifier.width(8.dp))
        Text(
            tr("${row.credits} 크레딧", "${row.credits} credits", "${row.credits}クレジット", "${row.credits} क्रेडिट", es = "${row.credits} créditos"),
            color = DokiColors.PrimaryText, fontSize = 15.sp, fontWeight = FontWeight.SemiBold,
            modifier = Modifier.weight(1f),
        )
        Text(
            row.price,
            color = if (enabled) Color.White else Color.White.copy(alpha = 0.5f),
            fontSize = 14.sp, fontWeight = FontWeight.Bold,
            modifier = Modifier.clip(RoundedCornerShape(10.dp)).background(DokiColors.CreditOrange).padding(horizontal = 12.dp, vertical = 7.dp),
        )
    }
}
