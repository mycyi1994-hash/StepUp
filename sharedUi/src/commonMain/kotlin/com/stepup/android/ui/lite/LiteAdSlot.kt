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
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.platform.testTag
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.ui.res.*

/**
 * 라이트 광고 자리(시안의 회색 광고 칸) — 광고 SDK 는 아직 없다.
 *
 * 테스트 판(debug · qa)은 시안처럼 회색 자리표시 + "광고" 딱지를 그리고, 스토어 판은 아무것도 그리지 않는다(라이트는 테스트 판에만 있다).
 * 빈 자리를 남기지 않게(사용자) 부르는 쪽이 남은 높이를 주면(`Modifier.weight(1f)`) 그만큼 늘어난다 —
 * 낮으면 한 줄짜리 띠(64), 높으면 위에 그림 자리가 있는 카드.
 */
@Composable
fun LiteAdSlot(modifier: Modifier = Modifier, minHeight: Dp = 64.dp, shown: Boolean = LiteAds.PLACEHOLDER) {
    if (!shown) return
    val c = Lite.colors
    val ad = stringResource(Res.string.lsh_ad)
    val shape = RoundedCornerShape(20.dp)
    BoxWithConstraints(
        modifier.fillMaxWidth().heightIn(min = minHeight).clip(shape).background(c.panel, shape).border(1.dp, c.line, shape)
            .semantics { contentDescription = ad }.testTag("lite-ad"),
    ) {
        val tall = maxHeight != Dp.Infinity && maxHeight >= TALL
        if (tall) {
            Column(Modifier.fillMaxSize()) {
                Box(Modifier.fillMaxWidth().weight(1f).background(Brush.linearGradient(listOf(c.adBar2, c.adBar))))
                AdLine(ad, thumb = 36.dp, modifier = Modifier.fillMaxWidth())
            }
        } else {
            AdLine(ad, thumb = 44.dp, modifier = Modifier.fillMaxSize().heightIn(min = minHeight))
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
    val PLACEHOLDER: Boolean get() = com.stepup.android.core.AppBuild.TEST_TOOLS
}

/** 이 높이부터 그림 자리가 있는 큰 카드 */
private val TALL = 132.dp
