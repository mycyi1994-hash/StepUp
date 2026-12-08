package com.stepup.android.ads

/**
 * 라이트 광고 · 플러스 구독(2026-12-08 LITE 경제 2판 — docs/lite-economy-v2-2026-12-08.md)이 함께 쓰는 값.
 *
 * 광고 SDK(Google Mobile Ads) · 결제 라이브러리(Play Billing)는 테스트 판(debug · qa)에만 들어간다 — `src/liteAds/` 의
 * [LiteAdsImpl] · [LiteBillingImpl]. 스토어 판(release · storePreview)은 `src/noLiteAds/` 의 같은 이름 빈 자리라
 * 아무것도 띄우지 않는다(라이트를 스토어에 열 때 옮긴다). 화면은 이 파일의 모양만 안다.
 */
object LiteMoney {
    /** Play Console 구독 상품 id — 서버 `lite_plus.product_id` · 엣지 함수 play-billing 과 같다 */
    const val PLUS_PRODUCT = "lite_plus_monthly"
}

/** 보상형 광고 한 편의 끝 */
sealed interface RewardedOutcome {
    /** 끝까지 봐서 보상을 받을 자격(onUserEarnedReward) — 앱은 이어서 서버 `lite_ad_finish` 를 부른다 */
    data object Earned : RewardedOutcome

    /** 보상 전에 닫았다 */
    data object Dismissed : RewardedOutcome

    /** 광고를 받지 못했거나 띄우지 못했다(채울 광고 없음 · 연결 끊김 …) — [code] 는 SDK 의 오류 번호(로그용) */
    data class Failed(val code: Int) : RewardedOutcome

    /** 이 판에는 광고 SDK 가 없다 */
    data object Unavailable : RewardedOutcome
}

/** 플러스 구독 상품(Play 에서 받은 값) */
data class PlusOffer(val productId: String, val offerToken: String, val priceText: String)

/** Play 가 알려 준 플러스 구매 — 서버(엣지 함수 play-billing)가 확인해야 효력이 있다 */
data class PlusPurchase(val productId: String, val purchaseToken: String, val acknowledged: Boolean)

/** 플러스 사기의 끝 */
sealed interface PlusBuyOutcome {
    data class Bought(val purchase: PlusPurchase) : PlusBuyOutcome

    /** 결제 창을 닫았다 */
    data object Cancelled : PlusBuyOutcome

    /** 이미 가진 구독 — [purchase] 가 있으면 서버에 다시 확인시킨다 */
    data class AlreadyOwned(val purchase: PlusPurchase?) : PlusBuyOutcome

    data class Failed(val code: Int) : PlusBuyOutcome

    /** 이 판에는 결제 라이브러리가 없거나 Play 에 상품이 없다 */
    data object Unavailable : PlusBuyOutcome
}
