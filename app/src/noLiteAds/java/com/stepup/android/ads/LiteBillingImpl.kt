package com.stepup.android.ads

import android.app.Activity
import android.content.Context

/**
 * 스토어 판(release · storePreview)의 빈 자리 — 결제 라이브러리가 없다. 테스트 판의 같은 이름은 `src/liteAds/`.
 * 두 파일의 이름 · 모양을 함께 바꾼다.
 */
object LiteBillingImpl {
    /** 이 판에 결제 라이브러리가 있는가 */
    val available: Boolean get() = false

    /** 플러스 상품 · 가격 — Play 에 상품이 없거나 Play 밖에서 깐 앱이면 null */
    suspend fun plusOffer(context: Context): PlusOffer? = null

    /** 플러스 결제 창 — [accountId] 는 Play 의 obfuscatedAccountId(서버가 구매를 이 계정에 묶는다) */
    suspend fun buyPlus(activity: Activity, accountId: String): PlusBuyOutcome = PlusBuyOutcome.Unavailable

    /** 이 기기의 Play 계정이 가진 플러스 구매(되살리기 · 서버 다시 확인용) */
    suspend fun ownedPlus(context: Context): List<PlusPurchase> = emptyList()
}
