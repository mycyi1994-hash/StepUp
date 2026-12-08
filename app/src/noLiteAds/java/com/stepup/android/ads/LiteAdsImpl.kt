package com.stepup.android.ads

import android.app.Activity
import android.content.Context
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier

/**
 * 스토어 판(release · storePreview)의 빈 자리 — 광고 SDK 가 없다. 테스트 판의 같은 이름은 `src/liteAds/`.
 * 두 파일의 이름 · 모양을 함께 바꾼다.
 */
object LiteAdsImpl {
    /** 이 판에 광고 SDK 가 있는가 */
    val available: Boolean get() = false

    /** 광고 SDK 를 깨운다 — 라이트 화면에 처음 들어갈 때 한 번(여러 번 불러도 된다) */
    fun init(context: Context) = Unit

    /**
     * 네이티브 광고 한 칸. 광고를 받기 전 · 못 받았으면 [fallback] 을 그린다.
     * [tall] 이면 그림이 큰 카드, 아니면 한 줄 띠.
     */
    @Composable
    fun NativeAdBox(modifier: Modifier, tall: Boolean, fallback: @Composable () -> Unit) {
        fallback()
    }

    /**
     * 보상형 광고 한 편 — [userId] · [ticket] 은 AdMob 서버 확인(SSV)의 user_id · custom_data 로 실린다.
     * 끝날 때까지 기다린다.
     */
    suspend fun showRewarded(activity: Activity, userId: String, ticket: String): RewardedOutcome = RewardedOutcome.Unavailable
}
