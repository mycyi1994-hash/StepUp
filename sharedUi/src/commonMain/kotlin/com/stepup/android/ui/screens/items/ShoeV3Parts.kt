package com.stepup.android.ui.screens.items

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.CompositingStrategy
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import org.jetbrains.compose.resources.stringResource
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import com.stepup.ui.res.*
import com.stepup.android.domain.ShoeRules
import com.stepup.android.domain.ShoeTier
import com.stepup.android.domain.Sneaker
import com.stepup.android.domain.StatV5Live
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.components.label
import com.stepup.android.ui.screens.customize.BarStat
import com.stepup.android.ui.screens.customize.statBars
import com.stepup.android.ui.theme.StepUpFonts
import androidx.compose.ui.text.intl.Locale
import kotlin.math.max

/*
 * 신발 탭 리디자인(2026-12-01 — docs/redesign/shoes-2026-12-01)의 함께 쓰는 조각: 등급 색 칩 · 숫자 + 작은 단위 · 능력치 넷(값은 신발 화면과 같은 셈) ·
 * 파란 무대 바탕(혼자 러닝 출발 전 무대와 같은 빛 · 고리) · 가는 막대 · 그림자 신발(도감의 없는 모델).
 * 값은 모두 서버 값이다 — 행운은 5판(StatV5Live)이 켜진 신발에서만, 없으면 줄을 만들지 않는다.
 */

/** 등급 색(시안 공통) — 일반 · 레어 · 에픽 · 레전더리 · 레드라인 · 피니시 */
fun tierColor(tier: ShoeTier): Color = when (tier) {
    ShoeTier.COMMON -> Color(0xFF8A94A6)
    ShoeTier.RARE -> Color(0xFF2453E6)
    ShoeTier.EPIC -> Color(0xFF7B5CFF)
    ShoeTier.LEGENDARY -> Color(0xFFE39B1D)
    ShoeTier.REDLINE -> Color(0xFFE5484D)
    ShoeTier.FINISH -> Color(0xFF0E1424)
}

/** 신발 그림 뒤 옅은 바탕 — 등급 색을 아주 옅게(어두운 테마는 남색 면 위에 조금 더) */
@Composable
fun tierWash(tier: ShoeTier): Color {
    val c = StepUpUi.colors
    return if (tier == ShoeTier.COMMON || tier == ShoeTier.FINISH) c.fill
    else tierColor(tier).copy(alpha = if (c.dark) .22f else .10f)
}

internal val StageLight = Color(0xFF5C8CFF)
internal val StageMid = Color(0xFF2453E6)
internal val StageDeep = Color(0xFF1A3BB0)
internal val V3Efficiency = Color(0xFF2453E6)
internal val V3Comfort = Color(0xFF7B5CFF)
internal val V3Durability = Color(0xFF16B27F)
internal val V3Low = Color(0xFFFF7A1A)
internal val V3Luck = Color(0xFFE39B1D)

/**
 * 등급 칩 — 등급 색 바탕 · 흰 글자. [onStage] 면 파란 무대 위라 흰 바탕 · 등급 색 글자(일반은 회색).
 * 피니시(검정)는 어두운 테마에서 가는 테두리로 바탕과 가른다.
 */
@Composable
fun TierChip(tier: ShoeTier, modifier: Modifier = Modifier, onStage: Boolean = false, small: Boolean = false) {
    val c = StepUpUi.colors
    val shape = RoundedCornerShape(50)
    val bg = if (onStage) Color.White else tierColor(tier)
    val ink = if (onStage) (if (tier == ShoeTier.COMMON) Color(0xFF6B7487) else tierColor(tier)) else Color.White
    Text(
        tier.label(), color = ink, fontSize = if (small) 12.sp else 14.sp, fontWeight = FontWeight.Bold, maxLines = 1,
        modifier = modifier.clip(shape).background(bg, shape)
            .then(if (!onStage && tier == ShoeTier.FINISH && c.dark) Modifier.border(1.dp, Color.White.copy(alpha = .35f), shape) else Modifier)
            .padding(horizontal = if (small) 10.dp else 12.dp, vertical = if (small) 3.dp else 4.dp),
    )
}

/** 숫자(숫자 글꼴)와 작은 단위(한글 글꼴) — "29 분" · "+4.2 %". 단위가 없으면 숫자만 */
fun numberWithUnit(number: String, unit: String?, size: TextUnit, unitScale: Float = .6f): AnnotatedString = buildAnnotatedString {
    withStyle(SpanStyle(fontFamily = StepUpFonts.numbers, fontSize = size, fontWeight = FontWeight.SemiBold, fontFeatureSettings = "tnum")) {
        append(number)
    }
    if (!unit.isNullOrEmpty()) {
        withStyle(SpanStyle(fontFamily = StepUpFonts.sans, fontSize = size * unitScale, fontWeight = FontWeight.SemiBold)) {
            append(if (unit == "%") unit else " $unit")
        }
    }
}

/** 숫자 + 단위 글 — 숫자가 아닌 값(닳음 · 손상)은 한글 글꼴 그대로 */
@Composable
fun StatValueText(value: V3Value, size: TextUnit, color: Color, modifier: Modifier = Modifier) {
    when (value) {
        is V3Value.Number -> Text(numberWithUnit(value.number, value.unit, size), color = color, maxLines = 1, modifier = modifier,
            style = TextStyle(lineHeight = 1.1.em))
        is V3Value.Words -> Text(value.text, color = color, fontSize = size * .72f, fontWeight = FontWeight.Bold, maxLines = 1,
            modifier = modifier, fontFamily = StepUpFonts.sans)
    }
}

sealed interface V3Value {
    data class Number(val number: String, val unit: String?) : V3Value
    data class Words(val text: String) : V3Value
}

/** 능력치 한 칸 — 이름 · 값 · 막대(0 ~ 1) · 막대 색 · 값이 빨간가(곧 닳음 · 손상) */
data class V3Stat(val kind: V3StatKind, val label: String, val value: V3Value, val fraction: Float, val color: Color, val hot: Boolean = false)

enum class V3StatKind { EFFICIENCY, COMFORT, DURABILITY, LUCK }

/**
 * 신발 한 켤레의 능력치 — 효율 · 착화감 · 내구도(남은 분) · 행운(5판일 때만). 셈은 신발 화면과 같다(statBars · StatV5Live):
 * 효율 · 착화감은 지수(5판이면 착화감은 이 러닝 SUP +%), 내구도는 남은 내구도로 달리는 분(최대를 모르는 예전 신발은 남은 %).
 */
@Composable
fun shoeStatsV3(shoe: Sneaker, rules: ShoeRules): List<V3Stat> {
    val bars = statBars(shoe, rules).associateBy { it.stat }
    val v5 = StatV5Live.state.collectAsState().value?.shoe(shoe.id)
    val minuteUnit = stringResource(Res.string.v4s_unit_min)
    val urgent = repairUrgent(shoe, rules)
    val out = ArrayList<V3Stat>(4)
    bars[BarStat.EFFICIENCY]?.let {
        out += V3Stat(V3StatKind.EFFICIENCY, stringResource(Res.string.my_shoes_stat_efficiency), V3Value.Number(it.value, null), it.fraction, V3Efficiency)
    }
    bars[BarStat.COMFORT]?.let {
        val value = if (v5 != null) V3Value.Number("+" + "${com.stepup.android.domain.formatFixed((v5.comfortPct).toDouble(), 1)}", "%") else V3Value.Number(it.value, null)
        out += V3Stat(V3StatKind.COMFORT, stringResource(Res.string.sdv_stat_comfort), value, it.fraction, V3Comfort)
    }
    bars[BarStat.DURABILITY]?.let {
        val worn = durabilityWornOut(shoe)
        val value = when {
            v5?.damaged == true -> V3Value.Words(stringResource(Res.string.v5_damaged))
            worn -> V3Value.Words(stringResource(Res.string.v13_shoe_worn))
            shoe.server?.hasDurabilityMax == true -> V3Value.Number("${wholeMinutes(shoe, durabilityLeft(shoe), rules)}", minuteUnit)
            else -> V3Value.Number("${durabilityPercent(shoe)}", "%")
        }
        val hot = urgent || worn || v5?.damaged == true
        out += V3Stat(
            V3StatKind.DURABILITY, stringResource(Res.string.sdv_stat_durability), value, it.fraction,
            if (hot || durabilityPercent(shoe) < 30) V3Low else V3Durability, hot = hot,
        )
    }
    if (v5 != null) {
        out += V3Stat(
            V3StatKind.LUCK, stringResource(Res.string.v5_stat_luck), V3Value.Number("${com.stepup.android.domain.formatFixed((v5.luck).toDouble(), 0)}", null),
            (v5.luck / 100.0).toFloat(), V3Luck,
        )
    }
    return out
}

/** 가는 막대 — 바탕은 채움 색, 앞은 [color] */
@Composable
fun V3Bar(fraction: Float, color: Color, modifier: Modifier = Modifier, height: Dp = 6.dp, track: Color = StepUpUi.colors.fill) {
    Box(modifier.fillMaxWidth().height(height).clip(CircleShape).background(track)) {
        val f = fraction.coerceIn(0f, 1f)
        if (f > 0f) Box(Modifier.fillMaxWidth(f).height(height).clip(CircleShape).background(color))
    }
}

/**
 * 파란 무대 바탕(혼자 러닝 출발 전 무대와 같은 빛) — 밝은 파랑에서 짙은 파랑으로 번지는 둥근 빛, [ring] 이 있으면 그 자리(0 ~ 1)에 고리.
 * 움직이지 않는다(목록 · 상세의 머리라 계속 그리지 않게).
 */
fun Modifier.shoeStage(lightAt: Offset = Offset(.42f, .46f), ring: Offset? = null, ringWidth: Float = .37f): Modifier = drawBehind {
    val w = size.width
    val h = size.height
    drawRect(
        Brush.radialGradient(
            0f to StageLight, .5f to StageMid, 1f to StageDeep,
            center = Offset(w * lightAt.x, h * lightAt.y), radius = max(w, h) * .85f,
        ),
    )
    if (ring != null) {
        val c = Offset(w * ring.x, h * ring.y)
        val rx = w * ringWidth
        val ry = rx * .16f
        drawOval(Color.White.copy(alpha = .07f), topLeft = Offset(c.x - rx, c.y - ry), size = Size(rx * 2f, ry * 2f))
        drawOval(Color.White.copy(alpha = .45f), topLeft = Offset(c.x - rx, c.y - ry), size = Size(rx * 2f, ry * 2f), style = Stroke(1.5.dp.toPx()))
    }
}

/** 그림을 한 색 그림자로 — 도감의 아직 없는 모델(모양은 남아 무엇이 올지 읽힌다) */
fun Modifier.silhouette(color: Color): Modifier =
    graphicsLayer { compositingStrategy = CompositingStrategy.Offscreen }
        .drawWithContent {
            drawContent()
            drawRect(color, blendMode = BlendMode.SrcIn)
        }

/** 흰 카드 둘레 — 밝은 테마는 옅은 회색 선, 어두운 테마는 남색 면만 */
@Composable
fun Modifier.v3Card(shape: RoundedCornerShape = RoundedCornerShape(20.dp)): Modifier {
    val c = StepUpUi.colors
    return this.clip(shape).background(c.card, shape)
        .then(if (c.dark) Modifier else Modifier.border(1.dp, Color(0xFFE6E9F0), shape))
}

/** "Lv.3" — 글자 Lv 는 한글 글꼴 옆이라 숫자 글꼴 하나로 */
@Composable
fun LevelText(level: Int, color: Color, size: TextUnit = 17.sp, modifier: Modifier = Modifier) {
    Text("Lv.$level", color = color, fontFamily = StepUpFonts.numbers, fontSize = size, fontWeight = FontWeight.Medium, maxLines = 1,
        modifier = modifier.padding(start = 0.dp))
}
