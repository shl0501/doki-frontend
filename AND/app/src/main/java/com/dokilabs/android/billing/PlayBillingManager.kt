package com.dokilabs.android.billing

import android.app.Activity
import android.content.Context
import android.util.Log
import com.android.billingclient.api.BillingClient
import com.android.billingclient.api.BillingClientStateListener
import com.android.billingclient.api.BillingFlowParams
import com.android.billingclient.api.BillingResult
import com.android.billingclient.api.ConsumeParams
import com.android.billingclient.api.PendingPurchasesParams
import com.android.billingclient.api.ProductDetails
import com.android.billingclient.api.Purchase
import com.android.billingclient.api.PurchasesUpdatedListener
import com.android.billingclient.api.QueryProductDetailsParams
import com.android.billingclient.api.QueryPurchasesParams
import com.dokilabs.android.network.DokiRepository
import com.dokilabs.android.network.DokiSession
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import java.security.MessageDigest
import kotlin.coroutines.resume
import kotlin.coroutines.resumeWithException

/** 서버가 내려준 크레딧 상품 하나. [storeProductId] 가 없으면 이 플랫폼에서 팔지 않는 상품이다. */
data class CreditPackage(val id: Int, val credits: Int, val storeProductId: String?)

/** `POST /api/v1/payments/iap/google` 응답. status 는 "granted" 또는 "already_granted". */
data class IapGrant(val status: String, val creditsGranted: Int, val balance: Int?)

/** 화면이 듣는 결제 결과. */
sealed interface BillingEvent {
    /** 서버가 지급(또는 이미 지급)했고 구매를 소비했다. */
    data class Granted(val creditsGranted: Int, val balance: Int?) : BillingEvent
    /** 결제가 보류 중(편의점 결제 등). 완료되면 다음 복구 때 지급된다. */
    data object Pending : BillingEvent
    data object Cancelled : BillingEvent
    /** Play 쪽 실패(연결·상품 없음 등). */
    data object Failed : BillingEvent
    /** 결제는 됐지만 서버 확인이 실패했다. 소비하지 않았으니 다음 복구 때 다시 보낸다. */
    data object VerifyFailed : BillingEvent
}

/**
 * Google Play Billing — 크레딧 소모성 상품(INAPP).
 *
 * 흐름: [launch] → Play 결제창 → [onPurchasesUpdated] → PURCHASED 면 서버(`/payments/iap/google`)에
 * 토큰을 넘기고, 서버가 지급을 확인한 **뒤에만** [BillingClient.consumeAsync]. 서버가 실패하면
 * 소비하지 않는다 — 소비 안 된 구매는 Play 가 들고 있으므로 [recoverUnconsumed](앱 시작·충전 시트
 * 진입)가 다시 보낸다. 서버는 같은 토큰을 `already_granted` 로 받으므로 두 번 보내도 한 번만 준다.
 *
 * 앱 하나에 하나. 화면 생명주기와 상관없이 구매 콜백을 받아야 해서 object 다.
 */
object PlayBillingManager : PurchasesUpdatedListener {
    private const val TAG = "PlayBilling"

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val repository by lazy { DokiRepository() }

    private val _events = MutableSharedFlow<BillingEvent>(extraBufferCapacity = 8)
    val events: SharedFlow<BillingEvent> = _events
    private val _subscriptionEvents = MutableSharedFlow<BillingEvent>(extraBufferCapacity = 8)
    val subscriptionEvents: SharedFlow<BillingEvent> = _subscriptionEvents
    private val subscriptionIds = mutableSetOf("ping_daily", "ping_plus", "ping_premium")
    private var subscriptionLaunch = false

    @Volatile private var client: BillingClient? = null
    private val connectMutex = Mutex()

    /** 지금 서버에 보내는 중인 토큰. 결제 콜백과 복구가 같은 구매를 동시에 보내지 않게 한다. */
    private val inFlight = mutableSetOf<String>()
    private val inFlightLock = Any()

    fun init(context: Context) {
        if (client != null) return
        synchronized(this) {
            if (client != null) return
            client = BillingClient.newBuilder(context.applicationContext)
                .setListener(this)
                .enablePendingPurchases(PendingPurchasesParams.newBuilder().enableOneTimeProducts().build())
                .enableAutoServiceReconnection()
                .build()
        }
    }

    /** 연결돼 있으면 그대로, 아니면 연결한다. 실패하면 false. */
    private suspend fun connected(): BillingClient? {
        val billing = client ?: return null
        if (billing.isReady) return billing
        return connectMutex.withLock {
            if (billing.isReady) return@withLock billing
            val ok = suspendCancellableCoroutine { cont ->
                billing.startConnection(object : BillingClientStateListener {
                    override fun onBillingSetupFinished(result: BillingResult) {
                        if (cont.isActive) cont.resume(result.responseCode == BillingClient.BillingResponseCode.OK)
                    }

                    override fun onBillingServiceDisconnected() {
                        if (cont.isActive) cont.resume(false)
                    }
                })
            }
            if (ok) billing else null.also { Log.w(TAG, "billing connection failed") }
        }
    }

    /** 스토어 상품 정보(현지 가격 포함). 스토어가 모르는 ID 는 결과에서 빠진다. */
    suspend fun queryProducts(productIds: List<String>, productType: String = BillingClient.ProductType.INAPP): Map<String, ProductDetails> {
        if (productIds.isEmpty()) return emptyMap()
        if (productType == BillingClient.ProductType.SUBS) subscriptionIds.addAll(productIds)
        val billing = connected() ?: throw IllegalStateException("PLAY_CONNECTION_UNAVAILABLE")
        val params = QueryProductDetailsParams.newBuilder()
            .setProductList(
                productIds.distinct().map {
                    QueryProductDetailsParams.Product.newBuilder()
                        .setProductId(it)
                        .setProductType(productType)
                        .build()
                },
            )
            .build()
        return suspendCancellableCoroutine { cont ->
            billing.queryProductDetailsAsync(params) { result, details ->
                if (!cont.isActive) return@queryProductDetailsAsync
                if (result.responseCode == BillingClient.BillingResponseCode.OK) {
                    cont.resume(details.productDetailsList.associateBy { it.productId })
                } else {
                    Log.w(TAG, "product query failed: ${result.responseCode}")
                    cont.resumeWithException(IllegalStateException("PLAY_PRODUCT_QUERY_FAILED:${result.responseCode}"))
                }
            }
        }
    }

    /** 결제창을 띄운다. 결과는 [events] 로 온다. 창을 못 띄우면 false. */
    suspend fun launch(activity: Activity, product: ProductDetails, memberId: Int?): Boolean {
        // 지급 대상은 로그인 토큰의 회원이다. 게스트는 결제창을 띄우지 않는다.
        if (!DokiSession.isMember) return false
        subscriptionLaunch = false
        val billing = connected() ?: return false
        val builder = BillingFlowParams.newBuilder()
            .setProductDetailsParamsList(
                listOf(BillingFlowParams.ProductDetailsParams.newBuilder().setProductDetails(product).build()),
            )
        // Play 가 이상 결제를 가려내는 데 쓴다. 회원 id 를 그대로 보내지 않고 해시한다(64자 이하).
        memberId?.takeIf { it > 0 }?.let { builder.setObfuscatedAccountId(sha256("doki-member:$it")) }
        val result = billing.launchBillingFlow(activity, builder.build())
        if (result.responseCode == BillingClient.BillingResponseCode.ITEM_ALREADY_OWNED) {
            // 지난 구매가 소비되지 않고 남아 있다 — 먼저 지급·소비해야 같은 상품을 다시 살 수 있다.
            recoverUnconsumed()
            return false
        }
        if (result.responseCode != BillingClient.BillingResponseCode.OK) {
            Log.w(TAG, "launch failed: ${result.responseCode} ${result.debugMessage}")
            return false
        }
        return true
    }

    override fun onPurchasesUpdated(result: BillingResult, purchases: MutableList<Purchase>?) {
        val target = if (subscriptionLaunch) _subscriptionEvents else _events
        when (result.responseCode) {
            BillingClient.BillingResponseCode.OK -> {
                val list = purchases.orEmpty()
                scope.launch { list.forEach {
                    if (it.products.any(subscriptionIds::contains)) deliverSubscription(it, true) else deliver(it, reportPending = true)
                } }
            }
            BillingClient.BillingResponseCode.USER_CANCELED -> target.tryEmit(BillingEvent.Cancelled)
            BillingClient.BillingResponseCode.ITEM_ALREADY_OWNED -> scope.launch {
                try {
                    if (subscriptionLaunch) recoverSubscriptions() else recoverUnconsumed()
                } catch (cancelled: CancellationException) {
                    throw cancelled
                } catch (_: Exception) {
                    target.tryEmit(BillingEvent.Failed)
                }
            }
            else -> {
                Log.w(TAG, "purchase failed: ${result.responseCode} ${result.debugMessage}")
                target.tryEmit(BillingEvent.Failed)
            }
        }
    }

    suspend fun launchSubscription(activity: Activity, product: ProductDetails, offerToken: String, termsDocumentId: Int): Boolean {
        if (!DokiSession.isMember || product.productType != BillingClient.ProductType.SUBS) return false
        val billing = connected() ?: return false
        val prepared = repository.prepareGoogleSubscription(product.productId, termsDocumentId)
        // 상위 플랜 변경: 이 기기 Google 계정의 지금 구독 토큰을 넘겨 교체 결제로 연다. 즉시·전액 결제라
        // 서버가 새 주문에 새 플랜의 월 크레딧을 지급한다(서버 docs/subscriptions.md Plan Change).
        val oldToken = if (prepared.change == "upgrade") activeSubscriptionToken(billing, except = product.productId) ?: return false else null
        subscriptionLaunch = true
        subscriptionIds.add(product.productId)
        val builder = BillingFlowParams.newBuilder().setObfuscatedAccountId(prepared.accountId)
            .setProductDetailsParamsList(listOf(BillingFlowParams.ProductDetailsParams.newBuilder()
                .setProductDetails(product).setOfferToken(offerToken).build()))
        if (oldToken != null) {
            builder.setSubscriptionUpdateParams(BillingFlowParams.SubscriptionUpdateParams.newBuilder()
                .setOldPurchaseToken(oldToken)
                .setSubscriptionReplacementMode(BillingFlowParams.SubscriptionUpdateParams.ReplacementMode.CHARGE_FULL_PRICE)
                .build())
        }
        return billing.launchBillingFlow(activity, builder.build()).responseCode == BillingClient.BillingResponseCode.OK
    }

    /** 이 기기 Google 계정이 가진 다른 구독의 토큰. 다른 계정에서 산 구독이면 null 이다. */
    private suspend fun activeSubscriptionToken(billing: BillingClient, except: String): String? {
        val purchases = suspendCancellableCoroutine<List<Purchase>> { cont ->
            billing.queryPurchasesAsync(QueryPurchasesParams.newBuilder().setProductType(BillingClient.ProductType.SUBS).build()) { result, list ->
                if (cont.isActive) cont.resume(if (result.responseCode == BillingClient.BillingResponseCode.OK) list else emptyList())
            }
        }
        return purchases.firstOrNull { it.purchaseState == Purchase.PurchaseState.PURCHASED && except !in it.products }?.purchaseToken
    }

    /** 구독은 소비하지 않는다. 서버가 검증·지급 후 acknowledge한다. */
    suspend fun recoverSubscriptions() {
        if (!DokiSession.isMember) return
        val billing = connected() ?: throw IllegalStateException("PLAY_CONNECTION_UNAVAILABLE")
        val purchases = suspendCancellableCoroutine<List<Purchase>> { cont ->
            billing.queryPurchasesAsync(QueryPurchasesParams.newBuilder().setProductType(BillingClient.ProductType.SUBS).build()) { result, list ->
                if (cont.isActive) {
                    if (result.responseCode == BillingClient.BillingResponseCode.OK) cont.resume(list)
                    else cont.resumeWithException(IllegalStateException("PLAY_RESTORE_FAILED"))
                }
            }
        }
        purchases.forEach { deliverSubscription(it, false) }
    }

    private suspend fun deliverSubscription(purchase: Purchase, reportPending: Boolean) {
        if (!DokiSession.isMember) return
        if (purchase.purchaseState == Purchase.PurchaseState.PENDING) {
            if (reportPending) _subscriptionEvents.tryEmit(BillingEvent.Pending)
            return
        }
        if (purchase.purchaseState != Purchase.PurchaseState.PURCHASED) return
        val token = purchase.purchaseToken
        synchronized(inFlightLock) { if (!inFlight.add(token)) return }
        try {
            repository.verifyGoogleSubscription(token)
            _subscriptionEvents.tryEmit(BillingEvent.Granted(0, null))
        } catch (cancelled: CancellationException) {
            throw cancelled
        } catch (error: Exception) {
            // 구독 토큰·HTTP 원문을 로그에 쓰지 않는다. 다음 앱 실행/복원에서 재시도한다.
            _subscriptionEvents.tryEmit(BillingEvent.VerifyFailed)
        } finally {
            synchronized(inFlightLock) { inFlight.remove(token) }
        }
    }

    /**
     * 소비 안 된 구매를 서버에 다시 보내고, 지급되면 소비한다. 앱 시작·충전 시트를 열 때 부른다.
     * 회원이 아니면 하지 않는다(지급할 계정이 없다).
     */
    suspend fun recoverUnconsumed() {
        if (!DokiSession.isMember) return
        val billing = connected() ?: return
        val purchases = suspendCancellableCoroutine<List<Purchase>> { cont ->
            billing.queryPurchasesAsync(
                QueryPurchasesParams.newBuilder().setProductType(BillingClient.ProductType.INAPP).build(),
            ) { result, list ->
                if (cont.isActive) {
                    cont.resume(if (result.responseCode == BillingClient.BillingResponseCode.OK) list else emptyList())
                }
            }
        }
        purchases.forEach { deliver(it, reportPending = false) }
    }

    private suspend fun deliver(purchase: Purchase, reportPending: Boolean) {
        when (purchase.purchaseState) {
            Purchase.PurchaseState.PENDING -> {
                if (reportPending) _events.tryEmit(BillingEvent.Pending)
                return
            }
            Purchase.PurchaseState.PURCHASED -> Unit
            else -> return
        }
        // 게스트·로그아웃 상태에서는 토큰을 서버로 보내지 않는다(지급할 계정이 없다). 소비하지 않고 두면
        // 로그인 때 DokiApp 의 복구([recoverUnconsumed])가 다시 보낸다.
        if (!DokiSession.isMember) return
        val token = purchase.purchaseToken
        val productId = purchase.products.firstOrNull() ?: return
        synchronized(inFlightLock) { if (!inFlight.add(token)) return }
        try {
            val grant = try {
                repository.verifyGooglePurchase(productId, token)
            } catch (error: CancellationException) {
                throw error
            } catch (error: Exception) {
                Log.w(TAG, "server verify failed: ${error.message}")
                _events.tryEmit(BillingEvent.VerifyFailed)
                return
            }
            if (grant.status != "granted" && grant.status != "already_granted") {
                Log.w(TAG, "server returned ${grant.status}; not consuming")
                _events.tryEmit(BillingEvent.VerifyFailed)
                return
            }
            // 서버가 지급을 기록한 뒤에만 소비한다. 소비가 실패해도 다음 복구에서 already_granted 로 다시 소비된다.
            consume(token)
            _events.tryEmit(BillingEvent.Granted(grant.creditsGranted, grant.balance))
        } finally {
            synchronized(inFlightLock) { inFlight.remove(token) }
        }
    }

    private suspend fun consume(token: String) {
        val billing = connected() ?: return
        val result = suspendCancellableCoroutine<BillingResult> { cont ->
            billing.consumeAsync(ConsumeParams.newBuilder().setPurchaseToken(token).build()) { result, _ ->
                if (cont.isActive) cont.resume(result)
            }
        }
        if (result.responseCode != BillingClient.BillingResponseCode.OK) {
            Log.w(TAG, "consume failed: ${result.responseCode} ${result.debugMessage}")
        }
    }

    private fun sha256(value: String): String =
        MessageDigest.getInstance("SHA-256").digest(value.toByteArray()).joinToString("") { "%02x".format(it) }
}
