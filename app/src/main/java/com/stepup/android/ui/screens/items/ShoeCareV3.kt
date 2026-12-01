package com.stepup.android.ui.screens.items

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Bolt
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.Shield
import androidx.compose.material.icons.rounded.Waves
import androidx.compose.material.icons.rounded.WbSunny
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.composed
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipRect
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.experience.feedbackClickable
import com.stepup.android.ui.theme.StepUpNumbers
import com.stepup.android.ui.theme.StepUpSans

/*
 * 신발 돌보기 3판(2026-12-01 신발 탭 리디자인 — docs/redesign/shoes-2026-12-01 의 06 포인트 · 07 수리 · 08 강화 · 11 경험치 병)의 부품.
 * 그림만 다룬다 — 값은 부르는 쪽이 서버 값으로 준다. 숫자는 숫자 글꼴(Saira), 단위 · 기호는 한글 글꼴로 작게([numberText]).
 */

/** 능력치 넷의 색 — 효율 파랑 · 착화감 보라 · 내구도 초록 · 행운 주황(어두운 테마는 조금 밝게) */
internal enum class CareStat { EFFICIENCY, COMFORT, DURABILITY, LUCK }

internal fun careStatColor(stat: CareStat, dark: Boolean): Color = when (stat) {
    CareStat.EFFICIENCY -> if (dark) Color(0xFF3D74FA) else Color(0xFF2453E6)
    CareStat.COMFORT -> if (dark) Color(0xFF8B74FF) else Color(0xFF7B5CFF)
    CareStat.DURABILITY -> if (dark) Color(0xFF22C493) else Color(0xFF14B88A)
    CareStat.LUCK -> if (dark) Color(0xFFF0AE33) else Color(0xFFE39B1D)
}

internal fun careStatIcon(stat: CareStat): ImageVector = when (stat) {
    CareStat.EFFICIENCY -> Icons.Rounded.Bolt
    CareStat.COMFORT -> Icons.Rounded.Waves
    CareStat.DURABILITY -> Icons.Rounded.Shield
    CareStat.LUCK -> Icons.Rounded.WbSunny
}

/** 수리 고리 — 지금 주황 · 수리 뒤 연두 */
internal val RepairNowOrange = Color(0xFFFF8A1F)
internal fun repairAfterGreen(dark: Boolean): Color = if (dark) Color(0xFF4ADE80) else Color(0xFF22C55E)

/** 경험치 보라(강화 고리 · 경험치 병) */
internal val XpViolet = Color(0xFF7B5CFF)
internal val XpBlue = Color(0xFF3D74FA)

/** 능력치 칸 — 색 네모 위 흰 아이콘 */
@Composable
internal fun StatTile(stat: CareStat, modifier: Modifier = Modifier, size: Dp = 48.dp) {
    val color = careStatColor(stat, StepUpUi.colors.dark)
    Box(modifier.size(size).clip(RoundedCornerShape(size * 0.3f)).background(color), contentAlignment = Alignment.Center) {
        Icon(careStatIcon(stat), contentDescription = null, tint = Color.White, modifier = Modifier.size(size * 0.5f))
    }
}

/**
 * 숫자 글 — 숫자(0 ~ 9 · . · , · + · −)는 숫자 글꼴로, 그 밖(분 · % · SUP · × · Lv.)은 한글 글꼴로 작게.
 * [unitScale] 은 숫자 크기에 대한 단위 크기 비율.
 */
internal fun numberText(
    text: String,
    size: TextUnit,
    color: Color,
    unitColor: Color = color,
    unitScale: Float = 0.62f,
    weight: FontWeight = FontWeight.Bold,
): AnnotatedString = buildAnnotatedString { appendNumber(text, size, color, unitColor, unitScale, weight) }

internal fun AnnotatedString.Builder.appendNumber(
    text: String,
    size: TextUnit,
    color: Color,
    unitColor: Color = color,
    unitScale: Float = 0.62f,
    weight: FontWeight = FontWeight.Bold,
) {
    val num = SpanStyle(fontFamily = StepUpNumbers, fontSize = size, color = color, fontWeight = weight, fontFeatureSettings = "tnum")
    val unit = SpanStyle(fontFamily = StepUpSans, fontSize = size * unitScale, color = unitColor, fontWeight = FontWeight.SemiBold)
    var i = 0
    while (i < text.length) {
        val digit = isNumberChar(text, i)
        var j = i
        while (j < text.length && isNumberChar(text, j) == digit) j++
        withStyle(if (digit) num else unit) { append(text.substring(i, j)) }
        i = j
    }
}

private fun isNumberChar(text: String, i: Int): Boolean {
    val ch = text[i]
    if (ch.isDigit()) return true
    // 숫자에 붙은 . , + − 만 숫자로("Lv." 의 점은 글자)
    val next = text.getOrNull(i + 1)
    val prev = text.getOrNull(i - 1)
    return when (ch) {
        '.', ',' -> prev?.isDigit() == true && next?.isDigit() == true
        '+', '-', '−' -> next?.isDigit() == true
        else -> false
    }
}

/**
 * 막대 — 지금 몫은 색으로 꽉, 더해질 몫은 같은 색 빗금. 줄어드는 몫(다시 나누기)은 옅게. 끝은 둥글다.
 */
@Composable
internal fun HatchedBar(now: Float, after: Float, color: Color, modifier: Modifier = Modifier) {
    val track = StepUpUi.colors.fill
    val n = now.coerceIn(0f, 1f)
    val a = after.coerceIn(0f, 1f)
    Canvas(modifier) {
        val h = size.height
        val r = CornerRadius(h / 2, h / 2)
        drawRoundRect(track, cornerRadius = r)
        val solid = minOf(n, a)
        if (a > n) {
            // 더해질 몫 — 빗금(기울인 짧은 막대)
            val start = size.width * n
            val end = size.width * a
            clipRect(left = start, right = end) {
                drawRoundRect(color.copy(alpha = .18f), cornerRadius = r)
                val step = 6.dp.toPx()
                val w = 3.dp.toPx()
                var x = start + 2.dp.toPx()
                while (x < end) {
                    drawRoundRect(color.copy(alpha = .65f), Offset(x, 0f), Size(w, h), CornerRadius(1f, 1f))
                    x += step
                }
            }
        } else if (n > a) {
            drawRoundRect(color.copy(alpha = .25f), Offset.Zero, Size(size.width * n, h), r)
        }
        if (solid > 0f) drawRoundRect(color, Offset.Zero, Size((size.width * solid).coerceAtLeast(h), h), r)
    }
}

/** − n + — 빼기는 옅은 회색 원, 더하기는 능력치 색 원(누를 수 없으면 흐리게). 누르는 넓이는 48 */
@Composable
internal fun PointStepper(
    count: Int,
    color: Color,
    canRemove: Boolean,
    canAdd: Boolean,
    onRemove: () -> Unit,
    onAdd: () -> Unit,
    removeCd: String,
    addCd: String,
    countCd: String,
    removeTag: String,
    addTag: String,
    countTag: String,
    editable: Boolean = true,
) {
    val c = StepUpUi.colors
    Row(verticalAlignment = Alignment.CenterVertically) {
        if (editable) {
            StepCircle("−", c.fill, c.label, canRemove, onRemove, removeCd, removeTag)
        }
        Text(
            "$count", style = androidx.compose.ui.text.TextStyle(fontFamily = StepUpNumbers, fontSize = 24.sp, fontWeight = FontWeight.Bold,
                color = c.label, fontFeatureSettings = "tnum"),
            textAlign = TextAlign.Center,
            modifier = Modifier.widthIn(min = 30.dp).semantics { contentDescription = countCd }.testTag(countTag),
        )
        if (editable) {
            StepCircle("+", color, Color.White, canAdd, onAdd, addCd, addTag)
        }
    }
}

@Composable
private fun StepCircle(mark: String, bg: Color, fg: Color, enabled: Boolean, onClick: () -> Unit, cd: String, tag: String) {
    Box(
        Modifier.size(48.dp).clip(CircleShape)
            .feedbackClickable(enabled = enabled, role = Role.Button, cue = com.stepup.android.ui.experience.FeedbackCue.Stepper, onClick = onClick)
            .semantics { contentDescription = cd }
            .testTag(tag),
        contentAlignment = Alignment.Center,
    ) {
        Box(Modifier.size(40.dp).alpha(if (enabled) 1f else .35f).clip(CircleShape).background(bg), contentAlignment = Alignment.Center) {
            Text(mark, color = fg, fontSize = 22.sp, fontWeight = FontWeight.Bold, fontFamily = StepUpSans)
        }
    }
}

/**
 * 남은 포인트 카드 — 파란 면, 왼쪽 "남은 포인트 N / M", 오른쪽 점: 이번에 나눈 몫은 능력치 색(옅게), 남은 몫은 빈 고리.
 * 점이 너무 많으면(16 넘게) 점을 그리지 않는다.
 */
@Composable
internal fun RemainingPointsCard(
    label: String,
    free: Int,
    of: Int,
    added: List<CareStat>,
    modifier: Modifier = Modifier,
    valueTag: String = "points-free-value",
) {
    val c = StepUpUi.colors
    val shape = RoundedCornerShape(24.dp)
    Row(
        modifier.fillMaxWidth().clip(shape).background(c.primary).padding(horizontal = 22.dp, vertical = 18.dp)
            .semantics(mergeDescendants = true) {},
        verticalAlignment = Alignment.CenterVertically,
    ) {
        androidx.compose.foundation.layout.Column(Modifier.weight(1f)) {
            Text(label, color = Color.White.copy(alpha = .88f), fontSize = 15.sp, fontWeight = FontWeight.SemiBold, fontFamily = StepUpSans)
            Row(verticalAlignment = Alignment.Bottom) {
                Text(
                    "$free", style = androidx.compose.ui.text.TextStyle(fontFamily = StepUpNumbers, fontSize = 44.sp, fontWeight = FontWeight.Bold,
                        color = Color.White, fontFeatureSettings = "tnum", lineHeight = 46.sp),
                    modifier = Modifier.testTag(valueTag),
                )
                if (of > 0) {
                    Text(
                        numberText(" / $of", 22.sp, Color.White.copy(alpha = .8f)),
                        modifier = Modifier.padding(start = 2.dp, bottom = 4.dp),
                    )
                }
            }
        }
        val dots = added.size + free.coerceAtLeast(0)
        if (dots in 1..16) {
            val d = when {
                dots <= 6 -> 28.dp
                dots <= 9 -> 22.dp
                else -> 15.dp
            }
            val gap = if (dots <= 9) 4.dp else 3.dp
            val perRow = if (dots <= 9) dots else (dots + 1) / 2
            androidx.compose.foundation.layout.Column(verticalArrangement = Arrangement.spacedBy(gap), horizontalAlignment = Alignment.End) {
                val all = added.map { it as CareStat? } + List(free.coerceAtLeast(0)) { null }
                all.chunked(perRow).forEach { line ->
                    Row(horizontalArrangement = Arrangement.spacedBy(gap)) {
                        line.forEach { stat ->
                            if (stat == null) {
                                Box(Modifier.size(d).clip(CircleShape).border(2.dp, Color.White.copy(alpha = .55f), CircleShape))
                            } else {
                                val tint = lerp(careStatColor(stat, false), Color.White, if (stat == CareStat.EFFICIENCY) .6f else .3f)
                                Box(Modifier.size(d).clip(CircleShape).background(tint).border(2.dp, Color.White.copy(alpha = .9f), CircleShape))
                            }
                        }
                    }
                }
            }
        }
    }
}

/**
 * 고리 — 바닥 옅은 원, 그 위 [after] 까지 [afterBrush](더해질 몫), 그 위 [now] 까지 [nowBrush]. 12시에서 시계 방향.
 */
@Composable
internal fun CareRing(
    now: Float,
    after: Float?,
    nowBrush: Brush,
    afterBrush: Brush,
    modifier: Modifier = Modifier,
    stroke: Dp = 14.dp,
    track: Color = StepUpUi.colors.fill,
) {
    Canvas(modifier) {
        val sw = stroke.toPx()
        val inset = sw / 2
        val arcSize = Size(size.width - sw, size.height - sw)
        val topLeft = Offset(inset, inset)
        drawArc(track, 0f, 360f, false, topLeft, arcSize, style = Stroke(sw))
        val a = after?.coerceIn(0f, 1f)
        if (a != null && a > now) {
            drawArc(afterBrush, -90f, 360f * a, false, topLeft, arcSize, style = Stroke(sw, cap = StrokeCap.Round))
        }
        val n = now.coerceIn(0f, 1f)
        if (n > 0f) drawArc(nowBrush, -90f, 360f * n, false, topLeft, arcSize, style = Stroke(sw, cap = StrokeCap.Round))
    }
}

/** 흰 카드(어두운 테마는 남색 면) — 둥근 모서리 · 옅은 선, [selected] 면 그 색 굵은 선 */
internal fun Modifier.careCard(radius: Dp = 22.dp, selected: Color? = null): Modifier = this.then(
    Modifier.composed {
        val c = StepUpUi.colors
        val shape = RoundedCornerShape(radius)
        Modifier.clip(shape).background(c.card).border(if (selected != null) 2.dp else 1.dp, selected ?: c.separator, shape)
    },
)

/** 고른 표시 — 고르면 색 원 + 흰 체크, 아니면 빈 고리 */
@Composable
internal fun CheckDot(selected: Boolean, color: Color, modifier: Modifier = Modifier) {
    val c = StepUpUi.colors
    Box(
        modifier.size(30.dp).clip(CircleShape)
            .background(if (selected) color else Color.Transparent)
            .border(2.dp, if (selected) color else c.separator, CircleShape),
        contentAlignment = Alignment.Center,
    ) {
        if (selected) {
            Icon(Icons.Rounded.Check, contentDescription = null, tint = Color.White, modifier = Modifier.size(18.dp))
        }
    }
}

/** 옅은 회색 칸 안의 신발 그림(목록 줄) */
@Composable
internal fun ShoeThumbBox(shoe: com.stepup.android.domain.Sneaker, modifier: Modifier = Modifier) {
    val c = StepUpUi.colors
    Box(modifier.clip(RoundedCornerShape(16.dp)).background(c.fillSecondary).padding(4.dp), contentAlignment = Alignment.Center) {
        com.stepup.android.ui.components.ShoeArtThumbnail(shoe, Modifier.fillMaxWidth(), failedTint = c.tertiaryLabel)
    }
}

/** 이름 | 값 한 줄(가는 선 없이) — 값은 [numberText] 로 */
@Composable
internal fun CareValueRow(label: String, value: AnnotatedString, modifier: Modifier = Modifier) {
    val c = StepUpUi.colors
    Row(modifier.fillMaxWidth().heightIn(min = 40.dp).semantics(mergeDescendants = true) {}, verticalAlignment = Alignment.CenterVertically) {
        Text(label, color = c.secondaryLabel, fontSize = 15.sp, fontFamily = StepUpSans, fontWeight = FontWeight.Medium, modifier = Modifier.weight(1f))
        Spacer(Modifier.width(8.dp))
        Text(value, maxLines = 1)
    }
}
