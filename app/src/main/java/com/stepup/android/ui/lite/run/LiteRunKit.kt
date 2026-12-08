package com.stepup.android.ui.lite.run

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Bolt
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.ColorMatrix
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.painter.BitmapPainter
import androidx.compose.ui.graphics.painter.Painter
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.imageResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.android.BuildConfig
import com.stepup.android.R
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.theme.StepUpNumbers
import com.stepup.android.ui.theme.StepUpSans

/*
 * 라이트 러닝 화면의 부품(2026-12-01 라이트 시안 03 ~ 12 — mock z03a … z12b). 색 · 글자는 앱 공용(StepUpUi)을 따르고,
 * 시안에만 있는 색(포인트 초록 · 정지 빨강 · 사람 동그라미)만 여기 둔다. 프로 러닝 부품(RunV3 · RunStyle)과 섞지 않는다 —
 * 라이트는 SUP · 신발 내구도 · 아이템 · 운을 보이지 않는다.
 */

internal object LiteInk {
    /** 포인트 칩 — 연한 초록 바탕 · 초록 P 동그라미 · 짙은 초록 글자(시안 06 · 12) */
    val PointFill = Color(0xFFE9FBF3)
    val PointDot = Color(0xFF14B08A)
    val PointText = Color(0xFF0B8F6A)
    val PointFillDark = Color(0xFF0E2A22)
    val PointTextDark = Color(0xFF6FE0BD)

    /** 정지 · 끝내기 빨강 */
    val Stop = Color(0xFFE5484D)
    val StopSoft = Color(0x26E5484D)

    /** 사람 동그라미 — 사진은 서버에 없다. 나는 늘 파랑(앱 주 색) */
    private val People = listOf(
        Color(0xFFF2A93B), Color(0xFF14B08A), Color(0xFFE5484D), Color(0xFF7B5CFF), Color(0xFF2EA6D9), Color(0xFFE86FB0),
    )

    fun person(id: String): Color = People[Math.floorMod(id.hashCode(), People.size)]

    /** 한 방 안의 [index] 번째 사람(나 빼고, 방 명단 차례) — 같은 방 사람끼리 색이 겹치지 않게 차례로 고른다 */
    fun personAt(index: Int): Color = People[Math.floorMod(index, People.size)]

    /** 모드 칩 바탕(시안 #EEF3FF) — 어두운 테마는 남색 면 */
    @Composable
    fun chipFill(): Color = if (StepUpUi.colors.dark) Color(0xFF172236) else Color(0xFFEEF3FF)
}

/** 시안의 숫자 글꼴(Saira Condensed SemiBold) */
internal fun liteNumber(size: TextUnit, color: Color) = TextStyle(
    fontFamily = StepUpNumbers, fontWeight = FontWeight.SemiBold, fontSize = size, lineHeight = size * 1.05f, color = color,
    fontFeatureSettings = "tnum",
)

/** 시안의 글 글꼴(Paperlogy) */
internal fun liteText(size: TextUnit, color: Color, weight: FontWeight = FontWeight.SemiBold) = TextStyle(
    fontFamily = StepUpSans, fontWeight = weight, fontSize = size, lineHeight = size * 1.35f, color = color,
    lineBreak = com.stepup.android.ui.components.KoreanLineBreak,
)

/** 흰 카드 — 둥근 22 · 옅은 테두리(시안 .qcard) */
@Composable
internal fun LiteCard(modifier: Modifier = Modifier, radius: Dp = 22.dp, content: @Composable ColumnScope.() -> Unit) {
    val c = StepUpUi.colors
    val shape = RoundedCornerShape(radius)
    Column(modifier.clip(shape).background(c.card).border(1.dp, c.separator, shape), content = content)
}

/** 숫자 칸 하나 — 이름 · 값 · 단위 */
internal data class LiteStat(val label: String, val value: String, val unit: String? = null, val tag: String? = null)

/** 숫자 칸 셋(거리 · 페이스 · 걸음 …) — 가운데 맞춤, 칸 사이 세로 줄 */
@Composable
internal fun LiteStats(stats: List<LiteStat>, modifier: Modifier = Modifier) {
    val c = StepUpUi.colors
    LiteCard(modifier.fillMaxWidth()) {
        Row(Modifier.fillMaxWidth().height(IntrinsicSize.Min)) {
            stats.forEachIndexed { i, stat ->
                if (i > 0) Box(Modifier.width(1.dp).fillMaxHeight().background(c.separator))
                Column(
                    Modifier.weight(1f).padding(vertical = 13.dp)
                        .semantics(mergeDescendants = true) { }
                        .then(if (stat.tag != null) Modifier.testTag(stat.tag) else Modifier),
                    horizontalAlignment = Alignment.CenterHorizontally,
                ) {
                    Text(stat.label, style = liteText(12.sp, c.secondaryLabel), maxLines = 1)
                    Spacer(Modifier.height(2.dp))
                    Row(verticalAlignment = Alignment.Bottom) {
                        Text(stat.value, style = liteNumber(24.sp, c.label), maxLines = 1)
                        if (stat.unit != null) {
                            Text(
                                stat.unit, style = liteText(16.sp, c.label, FontWeight.Medium), maxLines = 1,
                                modifier = Modifier.padding(start = 2.dp, bottom = 1.dp),
                            )
                        }
                    }
                }
            }
        }
    }
}

/** 큰 그림 한 부분만 — 스댕이 · 트랙을 한 장에서 자른다 */
@Composable
private fun cropPainter(id: Int, x: Int, y: Int, w: Int, h: Int): Painter {
    val img: ImageBitmap = ImageBitmap.imageResource(id)
    return remember(img, x, y, w, h) {
        val sx = x.coerceIn(0, img.width - 1)
        val sy = y.coerceIn(0, img.height - 1)
        BitmapPainter(img, IntOffset(sx, sy), IntSize(w.coerceAtMost(img.width - sx), h.coerceAtMost(img.height - sy)))
    }
}

/** 흐린 그림(일시정지) — 채도 40% */
private val Muted = ColorFilter.colorMatrix(ColorMatrix().apply { setToSaturation(0.4f) })

/** 달리는 스댕이 얼굴(둥근 틀, 흰 테) — 시안 03 · 06 · 12 */
@Composable
internal fun LitePupCircle(size: Dp, modifier: Modifier = Modifier, ring: Color = Color.White, ringWidth: Dp = 3.dp) {
    val dark = StepUpUi.colors.dark
    val painter = if (dark) cropPainter(R.drawable.home_pup_night, 210, 610, 620, 620)
    else cropPainter(R.drawable.home_pup_track, 170, 560, 640, 640)
    Box(
        modifier.size(size).clip(CircleShape).background(ring).padding(ringWidth).clip(CircleShape)
            .clearAndSetSemantics { },
    ) {
        Image(painter, contentDescription = null, modifier = Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
    }
}

/** 트랙 위 스댕이(둥근 22 카드) — 달리는 중 · 대기실 · 목록 머리. [muted] 면 일시정지(흐리게) */
@Composable
internal fun LitePupTrack(modifier: Modifier = Modifier, muted: Boolean = false, radius: Dp = 22.dp, focus: Float = 0.55f) {
    val dark = StepUpUi.colors.dark
    val shape = RoundedCornerShape(radius)
    // 스댕이가 한가운데 오게 위아래로 조금 자른 판(트랙 · 하늘)
    val painter = if (dark) cropPainter(R.drawable.home_pup_night, 0, 300, 941, 1100)
    else cropPainter(R.drawable.home_pup_track, 0, 330, 941, 1100)
    Box(modifier.clip(shape).clearAndSetSemantics { }) {
        Image(
            painter, contentDescription = null, modifier = Modifier.fillMaxSize(), contentScale = ContentScale.Crop,
            alignment = androidx.compose.ui.BiasAlignment(0f, (focus - 0.5f) * 2f),
            colorFilter = if (muted) Muted else null,
        )
    }
}

/** 지도 · 모드 칩 위 머리 칩 — "혼자 러닝" · "번개러닝 4명"(번개 그림) */
@Composable
internal fun LiteModeChip(text: String, modifier: Modifier = Modifier, bolt: Boolean = false) {
    val c = StepUpUi.colors
    Row(
        modifier.height(30.dp).clip(RoundedCornerShape(15.dp)).background(LiteInk.chipFill()).padding(horizontal = 12.dp)
            .testTag("lite-run-mode"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (bolt) {
            Icon(Icons.Rounded.Bolt, null, tint = c.primary, modifier = Modifier.size(15.dp))
            Spacer(Modifier.width(4.dp))
        }
        Text(text, style = liteText(13.sp, c.primary, FontWeight.Bold), maxLines = 1)
    }
}

/** 포인트 칩의 모습 — 확인 전(회색 · "확인 중") · 받음(초록 +N) · 받지 못함(회색) */
internal sealed interface LitePoints {
    data object Checking : LitePoints
    data class Earned(val points: Int) : LitePoints
    data object None : LitePoints
}

@Composable
internal fun LitePointsChip(points: LitePoints, modifier: Modifier = Modifier) {
    val c = StepUpUi.colors
    val dark = c.dark
    val text = when (points) {
        LitePoints.Checking -> stringResource(R.string.lite_run_points_checking)
        is LitePoints.Earned -> stringResource(R.string.lite_run_points_earned, points.points)
        LitePoints.None -> stringResource(R.string.lite_run_points_none)
    }
    val earned = points is LitePoints.Earned
    Row(
        modifier.height(32.dp).clip(RoundedCornerShape(16.dp))
            .background(if (earned) (if (dark) LiteInk.PointFillDark else LiteInk.PointFill) else c.fill)
            .padding(start = 5.dp, end = 12.dp)
            .semantics(mergeDescendants = true) { contentDescription = text }
            .testTag("lite-run-points"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            Modifier.size(22.dp).clip(CircleShape).background(if (earned) LiteInk.PointDot else c.tertiaryLabel),
            contentAlignment = Alignment.Center,
        ) {
            Text("P", style = liteText(12.sp, Color.White, FontWeight.Bold))
        }
        Spacer(Modifier.width(6.dp))
        Text(
            text,
            style = if (earned) liteNumber(17.sp, if (dark) LiteInk.PointTextDark else LiteInk.PointText)
            else liteText(14.sp, c.secondaryLabel),
            maxLines = 1,
        )
    }
}

/** 사람 동그라미 — 색만(사진은 서버에 없다). [me] 면 앱 주 색 */
@Composable
internal fun LitePersonDot(id: String, size: Dp, modifier: Modifier = Modifier, me: Boolean = false, ring: Dp = 0.dp, color: Color? = null) {
    val c = StepUpUi.colors
    Box(
        modifier.size(size).clip(CircleShape).background(c.card).padding(ring).clip(CircleShape)
            .background(if (me) c.primary else color ?: LiteInk.person(id)),
    )
}

/** 사람마다 동그라미 색 — 나는 주 색, 다른 사람은 방 명단 차례대로([LiteInk.personAt]). 대기실 · 달리는 중 · 끝이 같은 색 */
internal fun liteColors(ids: List<Pair<String, Boolean>>): Map<String, Color?> {
    var i = 0
    return ids.associate { (id, me) -> id to if (me) null else LiteInk.personAt(i++) }
}

/** 겹친 사람 동그라미 — 최대 [max] 개 */
@Composable
internal fun LiteFaces(ids: List<Pair<String, Boolean>>, size: Dp, modifier: Modifier = Modifier, max: Int = 4, ring: Dp = 2.dp) {
    val colors = liteColors(ids)
    Row(modifier, horizontalArrangement = Arrangement.spacedBy(-(size * 0.45f))) {
        ids.take(max).forEach { (id, me) -> LitePersonDot(id, size, me = me, ring = ring, color = colors[id]) }
    }
}

/**
 * 광고 자리(시안 06 · 12) — 라이트 셸이 정한 모습([com.stepup.android.ui.lite.LocalLiteAdMode])을 따른다: 2판 서버 + 광고 SDK 가 있는
 * 테스트 판은 진짜 네이티브 광고(받기 전 · 못 받으면 회색 자리), 1판 서버면 회색 자리 + "광고" 딱지, 플러스 · 광고 없는 하루면 그리지 않는다.
 * 스토어 판은 그리지 않는다(라이트 전체가 지금은 테스트 판에서만 보인다).
 */
@Composable
internal fun LiteAdSlot(modifier: Modifier = Modifier, height: Dp = 132.dp) {
    if (!BuildConfig.TEST_TOOLS) return
    val mode = com.stepup.android.ui.lite.LocalLiteAdMode.current
    if (mode == com.stepup.android.ui.lite.LiteAdMode.HIDDEN) return
    val c = StepUpUi.colors
    val shape = RoundedCornerShape(20.dp)
    val placeholder: @Composable () -> Unit = {
        Column(Modifier.fillMaxSize()) {
            Box(Modifier.fillMaxWidth().weight(1f).background(c.fillSecondary))
            Row(Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.size(36.dp).clip(RoundedCornerShape(10.dp)).background(c.fillSecondary))
                Spacer(Modifier.width(12.dp))
                Column(Modifier.weight(1f)) {
                    Box(Modifier.width(130.dp).height(10.dp).clip(RoundedCornerShape(5.dp)).background(c.fill))
                    Spacer(Modifier.height(7.dp))
                    Box(Modifier.width(190.dp).height(8.dp).clip(RoundedCornerShape(4.dp)).background(c.fillSecondary))
                }
                Text(
                    stringResource(R.string.lite_run_ad), style = liteText(11.sp, c.secondaryLabel),
                    modifier = Modifier.clip(RoundedCornerShape(6.dp)).background(c.fillSecondary).padding(horizontal = 6.dp, vertical = 2.dp),
                )
            }
        }
    }
    Box(
        modifier.fillMaxWidth().height(height).clip(shape).background(c.card).border(1.dp, c.separator, shape)
            .semantics(mergeDescendants = true) { }.testTag("lite-ad-slot"),
    ) {
        if (mode == com.stepup.android.ui.lite.LiteAdMode.NATIVE) {
            com.stepup.android.ads.LiteAdsImpl.NativeAdBox(Modifier.fillMaxSize(), tall = height >= 132.dp, fallback = placeholder)
        } else {
            placeholder()
        }
    }
}

/** 지도 카드 틀(둥근 24) — 지도 · 자리표시가 안에 */
@Composable
internal fun LiteMapFrame(modifier: Modifier = Modifier, content: @Composable BoxScope.() -> Unit) {
    val c = StepUpUi.colors
    val shape = RoundedCornerShape(24.dp)
    Box(modifier.clip(shape).background(c.mapBackground).border(1.dp, c.separator, shape), content = content)
}

/** 한 줄 안내(위치 꺼짐 · 오래 멈춤 · 과속 …) — 회색 알약 위 글. [warn] 이면 빨강 */
@Composable
internal fun LiteNotice(text: String, modifier: Modifier = Modifier, warn: Boolean = false) {
    val c = StepUpUi.colors
    Text(
        text, style = liteText(13.sp, if (warn) LiteInk.Stop else c.secondaryLabel), textAlign = TextAlign.Center,
        maxLines = 2, overflow = TextOverflow.Ellipsis,
        modifier = modifier.clip(RoundedCornerShape(14.dp)).background(if (warn) LiteInk.StopSoft else c.fill)
            .padding(horizontal = 12.dp, vertical = 7.dp).testTag("lite-run-notice"),
    )
}
