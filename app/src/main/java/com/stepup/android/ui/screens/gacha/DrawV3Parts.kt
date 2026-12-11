package com.stepup.android.ui.screens.gacha

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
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
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ColorFilter
import androidx.compose.ui.graphics.ColorMatrix
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.stepup.android.R
import com.stepup.android.domain.DrawKind
import com.stepup.android.domain.Faction
import com.stepup.android.domain.Rarity
import com.stepup.android.domain.ShoeCatalog
import com.stepup.android.domain.ShoeTier
import com.stepup.android.ui.components.LockCover
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.components.ambientClock
import com.stepup.android.ui.components.ambientOn
import com.stepup.android.ui.components.cachedPainterResource
import com.stepup.android.ui.components.label
import com.stepup.android.ui.components.shoeModelImageRes
import com.stepup.android.ui.components.sneakerImageRes
import com.stepup.android.ui.experience.FeedbackCue
import com.stepup.android.ui.experience.feedbackClickable
import com.stepup.android.ui.theme.StepUpNumbers
import com.stepup.android.ui.theme.StepUpSans
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

/*
 * 신발 탭 리디자인(2026-12-01 — docs/redesign/shoes-2026-12-01, 03 · 04 · 05 · 14 · 15 · 16 · 17 · 19) 뽑기 쪽 공통 조각.
 * 파란 무대(빗금) · 보라 카드(점) · 남색 빛줄기 바탕 · 등급 색 칩 · 숫자만 숫자 글꼴인 글(단위는 한글 글꼴로 작게) ·
 * 흰 카드 줄 · 꽉 찬 화면 창(상자 사기 · 기회 내역 · 뽑기 결과). 값은 모두 부르는 쪽이 서버 값으로 준다.
 */

internal val StageBlueTop = Color(0xFF3A6BF6)
internal val StageBlue = Color(0xFF2453E6)
internal val StageBlueDeep = Color(0xFF1D45C8)
internal val CardViolet = Color(0xFF7B5CFF)
internal val CardVioletDeep = Color(0xFF6747F0)
internal val ResultNavy = Color(0xFF1C2A8F)
internal val ResultNavyDeep = Color(0xFF0F1660)
internal val CheckGreen = Color(0xFF14B88A)

/** 등급 색(README 공통 — 일반 #8A94A6 · 레어 #2453E6 · 에픽 #7B5CFF · 레전더리 #E39B1D · 레드라인 #E5484D · 피니시 #0E1424) */
internal fun gradeColor(tier: ShoeTier): Color = when (tier) {
    ShoeTier.COMMON -> Color(0xFF8A94A6)
    ShoeTier.RARE -> Color(0xFF2453E6)
    ShoeTier.EPIC -> Color(0xFF7B5CFF)
    ShoeTier.LEGENDARY -> Color(0xFFE39B1D)
    ShoeTier.REDLINE -> Color(0xFFE5484D)
    ShoeTier.FINISH -> Color(0xFF0E1424)
}

internal fun tierOf(rarity: Rarity): ShoeTier = ShoeTier.entries.firstOrNull { it.rarity == rarity } ?: ShoeTier.COMMON

/** 등급 카드 바탕 — 옅은 등급 색(일반은 흰색) */
internal fun gradeTint(tier: ShoeTier): Color = when (tier) {
    ShoeTier.COMMON -> Color.White
    ShoeTier.RARE -> Color(0xFFE7EEFF)
    ShoeTier.EPIC -> Color(0xFFEFEAFF)
    ShoeTier.LEGENDARY -> Color(0xFFFFF3DC)
    ShoeTier.REDLINE -> Color(0xFFFFEAEA)
    ShoeTier.FINISH -> Color(0xFFE6F4F1)
}

/** 등급 칩 — 등급 색 바탕 · 흰 글자(또는 [inverted] 면 흰 바탕 · 등급 색 글자) */
@Composable
internal fun GradeChip(tier: ShoeTier, modifier: Modifier = Modifier, inverted: Boolean = false, big: Boolean = false) {
    val color = gradeColor(tier)
    Text(
        tier.label(),
        style = TextStyle(
            fontFamily = StepUpSans, fontWeight = FontWeight.Bold, fontSize = if (big) 17.sp else 14.sp,
            color = if (inverted) color else Color.White, letterSpacing = (-0.02).em,
        ),
        maxLines = 1,
        modifier = modifier.clip(CircleShape).background(if (inverted) Color.White else color)
            .padding(horizontal = if (big) 18.dp else 12.dp, vertical = if (big) 7.dp else 4.dp),
    )
}

private fun isNumberChar(text: String, i: Int): Boolean {
    val c = text[i]
    if (c.isDigit()) return true
    val prevDigit = i > 0 && text[i - 1].isDigit()
    val nextDigit = i + 1 < text.length && text[i + 1].isDigit()
    return when (c) {
        ',', '.' -> prevDigit && nextDigit
        '+', '-', '−' -> nextDigit
        else -> false
    }
}

/**
 * 숫자만 숫자 글꼴(Saira) · 나머지(회 · 보 · SUP · %)는 한글 글꼴로 작게 — 한 글(한 노드)이라 "13회"처럼 그대로 읽힌다.
 * 글자는 서버 값으로 만든 기존 문구(dv2_count 등)를 그대로 받는다.
 */
internal fun numberText(text: String, numSize: TextUnit, unitSize: TextUnit, unitColor: Color? = null): AnnotatedString = buildAnnotatedString {
    var i = 0
    while (i < text.length) {
        val num = isNumberChar(text, i)
        var j = i
        while (j < text.length && isNumberChar(text, j) == num) j++
        val part = text.substring(i, j)
        if (num) {
            withStyle(SpanStyle(fontFamily = StepUpNumbers, fontWeight = FontWeight.Bold, fontSize = numSize, letterSpacing = 0.em)) { append(part) }
        } else {
            withStyle(
                SpanStyle(
                    fontFamily = StepUpSans, fontWeight = FontWeight.Bold, fontSize = unitSize, letterSpacing = (-0.02).em,
                    color = unitColor ?: Color.Unspecified,
                ),
            ) { append(part) }
        }
        i = j
    }
}

@Composable
internal fun NumText(
    text: String,
    numSize: TextUnit,
    color: Color,
    modifier: Modifier = Modifier,
    unitSize: TextUnit = numSize * 0.5f,
    unitColor: Color? = null,
    align: TextAlign = TextAlign.Start,
) {
    Text(
        numberText(text, numSize, unitSize, unitColor),
        style = TextStyle(color = color, lineHeight = numSize * 1.08f, textAlign = align),
        maxLines = 1, softWrap = false, modifier = modifier,
    )
}

/** 상자 그림 — 무료(일반) 라벤더 뚜껑 · 상급 오프화이트 뚜껑. [gray] 면 받기 전(회색) */
@Composable
internal fun BoxArt(kind: DrawKind, modifier: Modifier = Modifier, gray: Boolean = false, description: String? = null) {
    val filter = remember(gray) { if (gray) ColorFilter.colorMatrix(ColorMatrix().apply { setToSaturation(0f) }) else null }
    Image(
        cachedPainterResource(if (kind == DrawKind.PREMIUM) R.drawable.draw_box_closed_premium else R.drawable.draw_box_closed_free),
        contentDescription = description, contentScale = ContentScale.Fit, colorFilter = filter,
        alpha = if (gray) 0.75f else 1f,
        modifier = modifier.aspectRatio(943f / 501f),
    )
}

/** 등급의 신발 그림 하나(확률 표 줄) — 새 도감의 그 등급 첫 모델, 없으면(일반) 예전 신발 그림 */
internal fun gradeArt(rarity: Rarity): Int? =
    ShoeCatalog.models.firstOrNull { it.rarity == rarity }?.let { shoeModelImageRes(it.id) }
        ?: sneakerImageRes(Faction.entries.first(), rarity, 0)

/** 파란 무대 바탕 — 위가 밝은 파랑, 비스듬한 흰 빗금 */
internal fun Modifier.blueStage(shape: RoundedCornerShape, top: Color = StageBlueTop, bottom: Color = StageBlue): Modifier =
    clip(shape).drawBehind {
        drawRect(Brush.verticalGradient(listOf(top, bottom)))
        val gap = 34.dp.toPx()
        val stroke = 16.dp.toPx()
        var x = -size.height
        while (x < size.width + size.height) {
            drawLine(Color.White.copy(alpha = 0.07f), Offset(x, size.height), Offset(x + size.height, 0f), stroke)
            x += gap
        }
    }

/** 보라 카드 바탕 — 옅은 점무늬 */
internal fun Modifier.violetDots(shape: RoundedCornerShape): Modifier =
    clip(shape).drawBehind {
        drawRect(Brush.verticalGradient(listOf(CardViolet, CardVioletDeep)))
        val gap = 22.dp.toPx()
        val r = 2.6.dp.toPx()
        var y = gap / 2
        var row = 0
        while (y < size.height) {
            var x = if (row % 2 == 0) gap / 2 else gap
            while (x < size.width) {
                drawCircle(Color.White.copy(alpha = 0.13f), r, Offset(x, y))
                x += gap
            }
            y += gap
            row++
        }
    }

/** 남색 빛줄기 바탕(뽑기 결과) — 가운데가 밝고 가장자리로 어둡다. 움직이지 않는다 */
@Composable
internal fun ResultRays(modifier: Modifier = Modifier) {
    Canvas(modifier) {
        drawRect(Brush.radialGradient(listOf(Color(0xFF3A4FC8), ResultNavy, ResultNavyDeep), Offset(size.width / 2, size.height * 0.45f), size.maxDimension * 0.75f))
        val center = Offset(size.width / 2f, size.height * .45f)
        val reach = size.maxDimension * 1.2f
        val n = 18
        val path = Path()
        for (i in 0 until n) {
            val a0 = (i * 2 * PI / n).toFloat()
            val a1 = a0 + (PI / n).toFloat()
            path.moveTo(center.x, center.y)
            path.lineTo(center.x + reach * cos(a0), center.y + reach * sin(a0))
            path.lineTo(center.x + reach * cos(a1), center.y + reach * sin(a1))
            path.close()
        }
        drawPath(path, Color.White.copy(alpha = .07f))
    }
}

/** 무대 아래 고리(납작한 타원) */
internal fun Modifier.stageRing(alpha: Float = 0.45f, centerY: Float = 0.84f, width: Float = 0.42f, height: Dp? = null): Modifier = drawBehind {
    val rx = size.width * width
    val ry = height?.toPx() ?: (size.height * 0.09f)
    val c = Offset(size.width / 2f, size.height * centerY)
    drawOval(Color.White.copy(alpha = 0.06f), Offset(c.x - rx, c.y - ry), Size(rx * 2, ry * 2))
    drawOval(Color.White.copy(alpha = alpha), Offset(c.x - rx, c.y - ry), Size(rx * 2, ry * 2), style = Stroke(1.5.dp.toPx()))
}

/** 파란 무대 위 알약 버튼 — [glass] 면 반투명 흰 면 · 흰 글자, 아니면 흰 면 · 파란 글자(주 행동) */
@Composable
internal fun StagePill(
    text: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    glass: Boolean = false,
    enabled: Boolean = true,
    ink: Color = StageBlue,
    busy: Boolean = false,
) {
    Box(
        modifier.heightIn(min = 54.dp).clip(CircleShape)
            .background(if (glass) Color.White.copy(alpha = .18f) else if (enabled) Color.White else Color.White.copy(alpha = .55f))
            .feedbackClickable(enabled = enabled && !busy, role = Role.Button, onClick = onClick)
            .padding(horizontal = 16.dp),
        contentAlignment = Alignment.Center,
    ) {
        if (busy) {
            com.stepup.android.ui.components.RunSpinner(Modifier.size(22.dp))
        } else {
            Text(
                text, maxLines = 1,
                style = TextStyle(
                    fontFamily = StepUpSans, fontWeight = FontWeight.ExtraBold, fontSize = 17.sp, letterSpacing = (-0.03).em,
                    color = if (glass) Color.White else if (enabled) ink else ink.copy(alpha = .6f), textAlign = TextAlign.Center,
                ),
            )
        }
    }
}

/** 무대 안 두 칸 탭(무료 · 상급) — 반투명 판 위 흰 칸 */
@Composable
internal fun StageTabs(
    labels: List<String>,
    selected: Int,
    onSelect: (Int) -> Unit,
    tags: List<String>,
    modifier: Modifier = Modifier,
    onCard: Boolean = false,
) {
    val c = StepUpUi.colors
    val track = if (onCard) c.fill else Color.White.copy(alpha = .16f)
    Row(
        modifier.fillMaxWidth().height(if (onCard) 48.dp else 46.dp).clip(RoundedCornerShape(16.dp)).background(track).padding(4.dp),
        horizontalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        labels.forEachIndexed { i, label ->
            val on = i == selected
            val thumb = if (onCard) (if (c.dark) c.elevated else Color.White) else Color.White
            val ink = when {
                onCard && on -> c.label
                onCard -> c.secondaryLabel
                on -> StageBlue
                else -> Color.White.copy(alpha = .82f)
            }
            Box(
                Modifier.weight(1f).fillMaxSize().clip(RoundedCornerShape(12.dp))
                    .then(if (on) Modifier.background(thumb) else Modifier)
                    .feedbackClickable(role = Role.Tab) { onSelect(i) }
                    .semantics { this.selected = on }
                    .testTag(tags[i]),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    label, maxLines = 1,
                    style = TextStyle(fontFamily = StepUpSans, fontWeight = if (on) FontWeight.ExtraBold else FontWeight.Bold, fontSize = 16.sp, color = ink),
                )
            }
        }
    }
}

/** 흰 카드 묶음의 한 줄 — 왼쪽 옅은 파란 칸의 아이콘 · 이름 · 오른쪽 꺾쇠 */
@Composable
internal fun MenuRow(icon: ImageVector, title: String, onClick: () -> Unit, tag: String) {
    val c = StepUpUi.colors
    Row(
        Modifier.fillMaxWidth().heightIn(min = 64.dp).feedbackClickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = 16.dp, vertical = 10.dp).testTag(tag),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            Modifier.size(42.dp).clip(RoundedCornerShape(14.dp)).background(c.primary.copy(alpha = if (c.dark) .22f else .09f)),
            contentAlignment = Alignment.Center,
        ) { Icon(icon, contentDescription = null, tint = c.accentText, modifier = Modifier.size(22.dp)) }
        Spacer(Modifier.width(14.dp))
        Text(title, style = StepUpUi.type.rowTitle.copy(fontSize = 17.sp, color = c.label), modifier = Modifier.weight(1f))
        Icon(Icons.Filled.ChevronRight, contentDescription = null, tint = c.tertiaryLabel, modifier = Modifier.size(22.dp))
    }
}

/** 흰 카드(둥근 22) — 줄 사이 얇은 선 */
@Composable
internal fun WhiteCard(modifier: Modifier = Modifier, content: @Composable ColumnScope.() -> Unit) {
    val c = StepUpUi.colors
    val shape = RoundedCornerShape(22.dp)
    Column(modifier.fillMaxWidth().clip(shape).background(c.card).border(1.dp, c.rim, shape), content = content)
}

@Composable
internal fun CardDivider() {
    Box(Modifier.fillMaxWidth().padding(horizontal = 16.dp).height(1.dp).background(StepUpUi.colors.separator))
}

/** 시트 · 창의 둥근 회색 닫기(✕) */
@Composable
internal fun CloseCircle(onClick: () -> Unit, tag: String, modifier: Modifier = Modifier) {
    val c = StepUpUi.colors
    val label = stringResource(R.string.common_close)
    Box(
        modifier.size(48.dp).clip(CircleShape).feedbackClickable(cue = FeedbackCue.Back, onClick = onClick)
            .semantics { contentDescription = label }.testTag(tag),
        contentAlignment = Alignment.Center,
    ) {
        Box(Modifier.size(38.dp).clip(CircleShape).background(c.fill), contentAlignment = Alignment.Center) {
            Icon(Icons.Filled.Close, contentDescription = null, tint = c.label, modifier = Modifier.size(20.dp))
        }
    }
}

/**
 * 꽉 찬 화면 창 — 상자 사기 · 기회 내역 · 뽑기 결과. 뒤로(와 [onDismiss])는 창만 닫는다. 잠금 화면 덮개가 덮고 있으면 띄우지 않는다.
 */
@Composable
internal fun DrawFullPage(onDismiss: () -> Unit, content: @Composable () -> Unit) {
    if (LockCover.hidesWindows()) return
    Dialog(
        onDismissRequest = onDismiss,
        properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false),
    ) {
        Box(Modifier.fillMaxSize()) { content() }
    }
}

/** 판의 머리 — 뒤로 · 제목 · (오른쪽) */
@Composable
internal fun PageHeader(title: String, onBack: () -> Unit, modifier: Modifier = Modifier, trailing: (@Composable () -> Unit)? = null) {
    val c = StepUpUi.colors
    Row(modifier.fillMaxWidth().heightIn(min = 60.dp), verticalAlignment = Alignment.CenterVertically) {
        com.stepup.android.ui.components.RunBackButton(onBack, tag = "draw-page-back", tint = c.label)
        Text(
            title, style = StepUpUi.type.section.copy(fontSize = 24.sp, color = c.label), maxLines = 1,
            modifier = Modifier.weight(1f).padding(start = 4.dp),
        )
        if (trailing != null) trailing()
    }
}

/** 오른쪽 꺾쇠가 붙은 파란 글자 링크 */
@Composable
internal fun ChevronLink(text: String, onClick: () -> Unit, tag: String, modifier: Modifier = Modifier) {
    val c = StepUpUi.colors
    Row(
        modifier.heightIn(min = 48.dp).clip(RoundedCornerShape(12.dp)).feedbackClickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = 8.dp).testTag(tag),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(text, style = TextStyle(fontFamily = StepUpSans, fontWeight = FontWeight.Bold, fontSize = 17.sp, color = c.accentText))
        Icon(Icons.Filled.ChevronRight, contentDescription = null, tint = c.accentText, modifier = Modifier.size(20.dp))
    }
}

/** 다른 화면(지갑 연결)에서 쓰는 보라 점무늬 · 상급 상자 */
internal fun violetDotsModifier(shape: RoundedCornerShape): Modifier = Modifier.violetDots(shape)

@Composable
internal fun PremiumBoxArt(modifier: Modifier = Modifier) = BoxArt(DrawKind.PREMIUM, modifier)

/** 무대 위 큰 상자 — 아래 고리 위에 상자 그림. [dim] 이면 흐리게(불러오는 중 · 실패) */
@Composable
internal fun StageBox(kind: DrawKind, modifier: Modifier = Modifier, dim: Boolean = false, maxWidth: Dp = 300.dp) {
    // 움직임(2026-12-11 시안 4) — 상자 뒤 빛줄기가 천천히 돌고, 3초마다 상자가 덜컹하며 뚜껑 틈으로 빛이 샌다. 흐린 상자(dim)는 가만히
    val on = ambientOn() && !dim
    val spin = ambientClock(on, 12_000, "stage-rays")
    val jolt = ambientClock(on, 3_000, "stage-jolt")
    val rayTint = if (kind == DrawKind.PREMIUM) Color(0xFFE6DAFF) else Color.White
    val maxPx = maxWidth
    // 상자 밑면이 고리 가운데에 앉는다 — 고리는 칸 높이의 80% 자리
    BoxWithConstraints(
        modifier
            .drawBehind {
                if (on) {
                    val (center, w) = stageBoxGeometry(maxPx.toPx())
                    drawStageRays(center, w * 1.05f, spin.value * 360f, rayTint)
                }
            }
            .stageRing(centerY = 0.80f, width = 0.40f, height = 34.dp),
    ) {
        val w = minOf(maxWidth, this.maxWidth * 0.84f, this.maxHeight * 1.2f)
        val h = w * (501f / 943f)
        val top = (this.maxHeight * 0.80f - h * 0.92f).coerceAtLeast(0.dp)
        BoxArt(
            kind,
            Modifier.align(Alignment.TopCenter).padding(top = top).width(w)
                .then(
                    if (on) Modifier.graphicsLayer {
                        val (deg, lift) = stageJolt(jolt.value)
                        transformOrigin = TransformOrigin(.5f, 1f)
                        rotationZ = deg
                        translationY = -lift * 4.dp.toPx()
                    } else Modifier,
                ),
            gray = dim,
            description = stringResource(R.string.draw_box_description),
        )
        if (on) {
            // 뚜껑 틈(상자 높이의 44% 자리)에서 새는 빛
            Canvas(Modifier.align(Alignment.TopCenter).padding(top = top + h * .36f).width(w).height(h * .16f)) {
                val a = stageLeak(jolt.value)
                if (a > 0f) {
                    drawOval(
                        Brush.radialGradient(
                            listOf(rayTint.copy(alpha = .95f * a), rayTint.copy(alpha = 0f)),
                            center = Offset(size.width / 2, size.height / 2), radius = size.width / 2,
                        ),
                        topLeft = Offset.Zero, size = size,
                    )
                }
            }
        }
    }
}

/** 무대 칸 안 상자의 가운데 · 너비(px) — 위 [StageBox] 의 자리 셈과 같다 */
private fun androidx.compose.ui.graphics.drawscope.DrawScope.stageBoxGeometry(maxPx: Float): Pair<Offset, Float> {
    val w = minOf(maxPx, size.width * 0.84f, size.height * 1.2f)
    val h = w * (501f / 943f)
    val top = (size.height * 0.80f - h * 0.92f).coerceAtLeast(0f)
    return Offset(size.width / 2f, top + h / 2f) to w
}

/** 상자 뒤 빛줄기 열둘 — 가운데가 밝고 끝으로 옅어진다, [deg] 만큼 돌아 있다 */
private fun androidx.compose.ui.graphics.drawscope.DrawScope.drawStageRays(center: Offset, reach: Float, deg: Float, tint: Color) {
    val brush = Brush.radialGradient(listOf(tint.copy(alpha = .26f), tint.copy(alpha = .1f), tint.copy(alpha = 0f)), center, reach)
    val path = Path()
    for (i in 0 until 12) {
        val a0 = Math.toRadians((deg + i * 30f).toDouble())
        val a1 = Math.toRadians((deg + i * 30f + 11f).toDouble())
        path.moveTo(center.x, center.y)
        path.lineTo(center.x + reach * kotlin.math.cos(a0).toFloat(), center.y + reach * kotlin.math.sin(a0).toFloat())
        path.lineTo(center.x + reach * kotlin.math.cos(a1).toFloat(), center.y + reach * kotlin.math.sin(a1).toFloat())
        path.close()
    }
    drawPath(path, brush)
}

/** 덜컹 — 3초 한 바퀴의 70% 까지 가만히, 그 뒤 좌우로 흔들리며 살짝 뜬다. (기울기 도, 뜬 몫 0 ~ 1) */
internal fun stageJolt(p: Float): Pair<Float, Float> {
    val keys = floatArrayOf(.70f, .74f, .78f, .82f, .86f, 1f)
    val degs = floatArrayOf(0f, -3f, 3f, -2f, 1f, 0f)
    val lifts = floatArrayOf(0f, 1f, 1f, 0f, 0f, 0f)
    if (p <= keys[0]) return 0f to 0f
    for (i in 1 until keys.size) {
        if (p <= keys[i]) {
            val f = (p - keys[i - 1]) / (keys[i] - keys[i - 1])
            return (degs[i - 1] + (degs[i] - degs[i - 1]) * f) to (lifts[i - 1] + (lifts[i] - lifts[i - 1]) * f)
        }
    }
    return 0f to 0f
}

/** 뚜껑 틈 빛의 세기 — 덜컹이 시작되면 켜졌다(78%) 잦아든다 */
internal fun stageLeak(p: Float): Float = when {
    p <= .68f -> 0f
    p <= .78f -> (p - .68f) / .10f
    p <= .90f -> 1f - .7f * (p - .78f) / .12f
    else -> .3f * (1f - (p - .90f) / .10f)
}
}
