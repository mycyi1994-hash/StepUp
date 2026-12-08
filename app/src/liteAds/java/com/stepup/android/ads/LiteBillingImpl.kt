package com.stepup.android.ads

import android.app.Activity
import android.content.Context
import android.os.Build
import android.util.Log
import com.android.billingclient.api.BillingClient
import com.android.billingclient.api.BillingClientStateListener
import com.android.billingclient.api.BillingFlowParams
import com.android.billingclient.api.BillingResult
import com.android.billingclient.api.PendingPurchasesParams
import com.android.billingclient.api.ProductDetails
import com.android.billingclient.api.Purchase
import com.android.billingclient.api.QueryProductDetailsParams
import com.android.billingclient.api.QueryPurchasesParams
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.coroutines.withTimeoutOrNull
import kotlin.coroutines.resume

/**
 * 라이트 플러스 구독 — Play Billing(테스트 판 debug · qa 에만). 스토어 판의 같은 이름은 `src/noLiteAds/`.
 *
 * 앱은 사고 · 가진 구매를 알려 줄 뿐이다. 효력은 서버가 Google Play 에 구매를 확인한 뒤에 생긴다(엣지 함수 play-billing —
 * 확인 · acknowledge 도 서버가 한다, 3일 안에 확인되지 않은 구매는 Play 가 돌려준다). Play 밖에서 깐 테스트 APK 는
 * Play 가 상품을 주지 않아 [plusOffer] 가 null 이다 — 내부 테스트 트랙으로 받은 앱에서만 실제로 결제된다.
 */
object LiteBillingImpl {
    private const val TAG = "LiteBilling"

    /** Robolectric(단위 검사 · 화면 캡처)에서는 Play 서비스가 없다 — 없는 판처럼 군다 */
    private val robolectric: Boolean = "robolectric" == Build.FINGERPRINT

    val available: Boolean get() = !robolectric

    private val lock = Mutex()

    @Volatile
    private var client: BillingClient? = null

    /** 지금 열린 결제 창의 답 — 결제 창은 한 번에 하나 */
    @Volatile
    private var waiting: CompletableDeferred<Pair<BillingResult, List<Purchase>?>>? = null

    suspend fun plusOffer(context: Context): PlusOffer? {
        val c = connected(context) ?: return null
        val details = plusDetails(c) ?: return null
        val offer = pickOffer(details) ?: return null
        val price = offer.pricingPhases.pricingPhaseList.lastOrNull()?.formattedPrice ?: return null
        return PlusOffer(details.productId, offer.offerToken, price)
    }

    suspend fun buyPlus(activity: Activity, accountId: String): PlusBuyOutcome {
        if (!available) return PlusBuyOutcome.Unavailable
        val c = connected(activity) ?: return PlusBuyOutcome.Unavailable
        val details = plusDetails(c) ?: return PlusBuyOutcome.Unavailable
        val offer = pickOffer(details) ?: return PlusBuyOutcome.Unavailable
        val params = BillingFlowParams.newBuilder()
            .setProductDetailsParamsList(
                listOf(
                    BillingFlowParams.ProductDetailsParams.newBuilder()
                        .setProductDetails(details)
                        .setOfferToken(offer.offerToken)
                        .build(),
                ),
            )
            // 서버가 이 구매를 이 계정에 묶는다(엣지 함수 play-billing 이 맞대어 본다) — Play 는 64자까지 받는다
            .setObfuscatedAccountId(accountId.take(64))
            .build()
        val answer = CompletableDeferred<Pair<BillingResult, List<Purchase>?>>()
        waiting = answer
        val launched = withContext(Dispatchers.Main) { c.launchBillingFlow(activity, params) }
        if (launched.responseCode != BillingClient.BillingResponseCode.OK) {
            waiting = null
            return outcomeOf(c, launched, null)
        }
        val (result, purchases) = answer.await()
        return outcomeOf(c, result, purchases)
    }

    suspend fun ownedPlus(context: Context): List<PlusPurchase> {
        val c = connected(context) ?: return emptyList()
        return queryOwned(c)
    }

    // ── 안쪽 ─────────────────────────────────────────────────────────

    private suspend fun outcomeOf(c: BillingClient, result: BillingResult, purchases: List<Purchase>?): PlusBuyOutcome =
        when (result.responseCode) {
            BillingClient.BillingResponseCode.OK -> {
                val bought = purchases.orEmpty().firstOrNull { LiteMoney.PLUS_PRODUCT in it.products }
                when {
                    bought == null -> PlusBuyOutcome.Failed(result.responseCode)
                    // 결제 수단이 늦게 확정되는 구매(편의점 결제 등) — 확정되면 다음에 [ownedPlus] 가 알려 준다
                    bought.purchaseState != Purchase.PurchaseState.PURCHASED -> PlusBuyOutcome.Cancelled
                    else -> PlusBuyOutcome.Bought(bought.toPlus())
                }
            }
            BillingClient.BillingResponseCode.USER_CANCELED -> PlusBuyOutcome.Cancelled
            BillingClient.BillingResponseCode.ITEM_ALREADY_OWNED -> PlusBuyOutcome.AlreadyOwned(queryOwned(c).firstOrNull())
            BillingClient.BillingResponseCode.BILLING_UNAVAILABLE,
            BillingClient.BillingResponseCode.FEATURE_NOT_SUPPORTED,
            BillingClient.BillingResponseCode.ITEM_UNAVAILABLE,
            -> PlusBuyOutcome.Unavailable
            else -> PlusBuyOutcome.Failed(result.responseCode)
        }

    private suspend fun connected(context: Context): BillingClient? {
        if (!available) return null
        return lock.withLock {
            val c = client ?: BillingClient.newBuilder(context.applicationContext)
                .setListener { result, purchases -> waiting?.also { waiting = null }?.complete(result to purchases) }
                .enablePendingPurchases(PendingPurchasesParams.newBuilder().enableOneTimeProducts().build())
                .enableAutoServiceReconnection()
                .build()
                .also { client = it }
            if (c.isReady) return@withLock c
            val ok = withTimeoutOrNull(CONNECT_MS) {
                suspendCancellableCoroutine { cont ->
                    c.startConnection(object : BillingClientStateListener {
                        override fun onBillingSetupFinished(result: BillingResult) {
                            if (cont.isActive) cont.resume(result.responseCode == BillingClient.BillingResponseCode.OK)
                        }

                        override fun onBillingServiceDisconnected() {
                            if (cont.isActive) cont.resume(false)
                        }
                    })
                }
            } ?: false
            if (ok) c else null.also { Log.i(TAG, "Play 결제에 연결하지 못했어요") }
        }
    }

    private suspend fun plusDetails(c: BillingClient): ProductDetails? {
        val params = QueryProductDetailsParams.newBuilder()
            .setProductList(
                listOf(
                    QueryProductDetailsParams.Product.newBuilder()
                        .setProductId(LiteMoney.PLUS_PRODUCT)
                        .setProductType(BillingClient.ProductType.SUBS)
                        .build(),
                ),
            )
            .build()
        return withTimeoutOrNull(CONNECT_MS) {
            suspendCancellableCoroutine { cont ->
                c.queryProductDetailsAsync(params) { result, found ->
                    val d = if (result.responseCode == BillingClient.BillingResponseCode.OK) {
                        found.productDetailsList.firstOrNull { it.productId == LiteMoney.PLUS_PRODUCT }
                    } else {
                        null
                    }
                    if (cont.isActive) cont.resume(d)
                }
            }
        }
    }

    /** 기본 요금제(할인 제안이 없는 것)를 먼저 — 없으면 처음 것 */
    private fun pickOffer(details: ProductDetails): ProductDetails.SubscriptionOfferDetails? {
        val offers = details.subscriptionOfferDetails.orEmpty()
        return offers.firstOrNull { it.offerId == null } ?: offers.firstOrNull()
    }

    private suspend fun queryOwned(c: BillingClient): List<PlusPurchase> {
        val params = QueryPurchasesParams.newBuilder().setProductType(BillingClient.ProductType.SUBS).build()
        return withTimeoutOrNull(CONNECT_MS) {
            suspendCancellableCoroutine { cont ->
                c.queryPurchasesAsync(params) { result, list ->
                    val owned = if (result.responseCode == BillingClient.BillingResponseCode.OK) {
                        list.filter { LiteMoney.PLUS_PRODUCT in it.products && it.purchaseState == Purchase.PurchaseState.PURCHASED }
                            .map { it.toPlus() }
                    } else {
                        emptyList()
                    }
                    if (cont.isActive) cont.resume(owned)
                }
            }
        }.orEmpty()
    }

    private fun Purchase.toPlus() = PlusPurchase(LiteMoney.PLUS_PRODUCT, purchaseToken, isAcknowledged)

    private const val CONNECT_MS = 15_000L
}
