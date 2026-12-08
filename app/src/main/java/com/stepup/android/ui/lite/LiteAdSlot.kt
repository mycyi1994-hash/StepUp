package com.stepup.android.ui.lite

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.android.R
import com.stepup.android.domain.lite.LiteMe

/**
 * 라이트 광고 자리(시안의 회색 광고 칸).
 *
 * 경제 2판(서버 0144)이 켜진 테스트 판(debug · qa)은 진짜 네이티브 광고(`LiteAdsImpl.NativeAdBox` — 받기 전 · 못 받으면 회색 자리표시),
 * 1판 서버면 예전처럼 회색 자리표시 + "광고" 딱지, 플러스 구독 · 광고 없는 하루면 아무것도 그리지 않는다([LocalLiteAdMode] — 라이트 셸이 정한다).
 * 스토어 판은 그리지 않는다(라이트는 테스트 판에만 있다).
 * 빈 자리를 남기지 않게(사용자) 부르는 쪽이 남은 높이를 주면(`Modifier.weight(1f)`) 그만큼 늘어난다 —
 * 낮으면 한 줄짜리 띠(64), 높으면 위에 그림 자리가 있는 카드.
 */
@Composable
fun LiteAdSlot(modifier: Modifier = Modifier, minHeight: Dp = 64.dp, shown: Boolean = liteAdsShown()) {
    val mode = LocalLiteAdMode.current
    if (!shown || mode == LiteAdMode.HIDDEN) return
    val c = Lite.colors
    val ad = stringResource(R.string.lsh_ad)
    val shape = RoundedCornerShape(20.dp)
    BoxWithConstraints(
        modifier.fillMaxWidth().heightIn(min = minHeight).clip(shape).background(c.panel, shape).border(1.dp, c.line, shape)
            .semantics { contentDescription = ad }.testTag("lite-ad"),
    ) {
        val tall = maxHeight != Dp.Infinity && maxHeight >= TALL
        val placeholder: @Composable () -> Unit = {
            if (tall) {
                Column(Modifier.fillMaxSize()) {
                    Box(Modifier.fillMaxWidth().weight(1f).background(Brush.linearGradient(listOf(c.adBar2, c.adBar))))
                    AdLine(ad, thumb = 36.dp, modifier = Modifier.fillMaxWidth())
                }
            } else {
                AdLine(ad, thumb = 44.dp, modifier = Modifier.fillMaxSize().heightIn(min = minHeight))
            }
        }
        if (mode == LiteAdMode.NATIVE) {
            com.stepup.android.ads.LiteAdsImpl.NativeAdBox(Modifier.fillMaxSize().heightIn(min = minHeight), tall, placeholder)
        } else {
            placeholder()
        }
    }
}

/** 광고 한 줄 — 작은 그림 자리 · 글 두 줄 자리 · "광고" 딱지 */
@Composable
private fun AdLine(ad: String, thumb: Dp, modifier: Modifier) {
    val c = Lite.colors
    Row(modifier.padding(horizontal = 14.dp, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
        Box(Modifier.size(thumb).clip(RoundedCornerShape(10.dp)).background(c.adFill))
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Box(Modifier.width(124.dp).height(10.dp).clip(RoundedCornerShape(5.dp)).background(c.adBar))
            Spacer(Modifier.height(8.dp))
            Box(Modifier.fillMaxWidth(.82f).height(8.dp).clip(RoundedCornerShape(4.dp)).background(c.adBar2))
        }
        Spacer(Modifier.width(10.dp))
        Text(
            ad, style = liteText(11.sp, c.label, FontWeight.SemiBold, 1.1f),
            modifier = Modifier.clip(RoundedCornerShape(6.dp)).background(c.adFill).padding(horizontal = 6.dp, vertical = 3.dp),
        )
    }
}

object LiteAds {
    /** 광고 자리표시를 그리는가 — 테스트 판만(스토어 판은 광고 SDK 가 붙기 전까지 아무것도 그리지 않는다) */
    val PLACEHOLDER: Boolean get() = com.stepup.android.BuildConfig.TEST_TOOLS

    /**
     * 광고 자리를 어떻게 그리나 — 플러스 · 광고 없는 하루면 없음, 2판 서버 + 광고 SDK 가 있는 판이면 진짜 네이티브 광고,
     * 그 밖(1판 서버 · 서버 값을 아직 못 읽음)은 자리표시를 그리는 판에서만 자리표시.
     */
    fun mode(me: LiteMe?, nowMs: Long, placeholders: Boolean = PLACEHOLDER, sdk: Boolean = com.stepup.android.ads.LiteAdsImpl.available): LiteAdMode {
        val economy = me?.economy
        return when {
            economy != null && economy.adsHidden(nowMs) -> LiteAdMode.HIDDEN
            economy != null && sdk -> LiteAdMode.NATIVE
            placeholders -> LiteAdMode.PLACEHOLDER
            else -> LiteAdMode.HIDDEN
        }
    }
}

/** 광고 자리의 모습 */
enum class LiteAdMode { HIDDEN, PLACEHOLDER, NATIVE }

/** 라이트 셸이 정한 광고 모습 — 셸 밖(화면 캡처 검사)에서는 자리표시를 그리는 판이면 자리표시 */
val LocalLiteAdMode = compositionLocalOf { if (LiteAds.PLACEHOLDER) LiteAdMode.PLACEHOLDER else LiteAdMode.HIDDEN }

/** 이 화면에 광고 자리가 있는가 — 화면이 남은 자리를 광고에 줄지 정한다 */
@Composable
fun liteAdsShown(): Boolean = LocalLiteAdMode.current != LiteAdMode.HIDDEN

/** 이 높이부터 그림 자리가 있는 큰 카드 */
private val TALL = 132.dp
