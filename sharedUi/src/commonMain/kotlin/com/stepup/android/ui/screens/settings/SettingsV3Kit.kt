package com.stepup.android.ui.screens.settings

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.painter.BitmapPainter
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.res.imageResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.IntSize
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.stepup.ui.res.*
import com.stepup.android.ui.components.StepUpUi
import com.stepup.android.ui.components.runTextStyle
import com.stepup.android.ui.experience.feedbackClickable

/*
 * 내 정보 · 설정 3판(2026-12-01 — docs/redesign/profile-2026-12-01) 부품. 흰 카드(어두운 테마는 남색 카드) 안 줄 목록,
 * 줄 사이 안쪽으로 들인 가는 선, 왼쪽 색 칸 아이콘, 오른쪽 값 · ">". 스위치 · 고르기 · 상태 칩 줄은 같은 카드에 들어간다.
 * 색은 앱 토큰(StepUpUi.colors) 그대로 — 예전 파란 톤 부품(BlueGroup · BlueNavRow)은 크루 화면이 쓰고 있어 그대로 둔다.
 */

/** 아이콘 칸의 색 — 파랑 · 보라 · 초록 · 주황 · 회색 */
enum class V3Tint(val ink: Color, val lightFace: Color) {
    Blue(Color(0xFF2453E6), Color(0xFFEAF0FF)),
    Violet(Color(0xFF7B5CFF), Color(0xFFF0ECFF)),
    Green(Color(0xFF14A37F), Color(0xFFE6F7F1)),
    Amber(Color(0xFFE39B1D), Color(0xFFFFF4E0)),
    Gray(Color(0xFF5B6478), Color(0xFFF0F2F6)),
    ;

    @Composable
    fun face(): Color = if (StepUpUi.colors.dark) ink.copy(alpha = .2f) else lightFace

    @Composable
    fun tint(): Color = if (StepUpUi.colors.dark) ink.copy(red = (ink.red + .25f).coerceAtMost(1f), green = (ink.green + .25f).coerceAtMost(1f), blue = (ink.blue + .1f).coerceAtMost(1f)) else ink
}

/** 카드 면 · 둘레 · 줄 사이 선 */
@Composable
internal fun v3Face(): Color = StepUpUi.colors.card

@Composable
internal fun v3Edge(): Color = if (StepUpUi.colors.dark) StepUpUi.colors.rim else Color(0xFFE6E8EE)

@Composable
internal fun v3Divider(): Color = if (StepUpUi.colors.dark) Color(0x17FFFFFF) else Color(0xFFEDEEF2)

val V3Radius = 24.dp

/** 카드 하나 — 둥근 흰 면 · 옅은 둘레 */
fun Modifier.v3Card(face: Color, edge: Color, radius: androidx.compose.ui.unit.Dp = V3Radius): Modifier {
    val shape = RoundedCornerShape(radius)
    return this.clip(shape).background(face, shape).border(1.dp, edge, shape)
}

/** 묶음 이름 — "러닝" · "앱". 제목으로 읽힌다 */
@Composable
fun V3GroupLabel(text: String, modifier: Modifier = Modifier) {
    val c = StepUpUi.colors
    Text(
        text, style = runTextStyle(15.sp, c.secondaryLabel, FontWeight.SemiBold),
        modifier = modifier.fillMaxWidth().padding(start = 4.dp, top = 10.dp, bottom = 10.dp).semantics { heading() },
    )
}

/**
 * 줄 묶음 — 카드 안에 줄을 위에서 아래로 쌓고 줄 사이에 안쪽으로 들인 가는 선을 긋는다. 줄은 제 면을 칠하지 않는다.
 */
@Composable
fun V3Group(modifier: Modifier = Modifier, inset: Boolean = true, content: @Composable () -> Unit) {
    val divider = v3Divider()
    val gaps = remember { ArrayList<Int>() }
    val pad = with(androidx.compose.ui.platform.LocalDensity.current) { (if (inset) 20.dp else 0.dp).toPx() }
    val line = with(androidx.compose.ui.platform.LocalDensity.current) { 1.dp.toPx() }
    Layout(
        content = content,
        modifier = modifier.fillMaxWidth().v3Card(v3Face(), v3Edge()).drawWithContent {
            drawContent()
            gaps.forEach { y ->
                drawLine(divider, Offset(pad, y + line / 2f), Offset(size.width - pad, y + line / 2f), strokeWidth = line)
            }
        },
    ) { measurables, constraints ->
        val loose = constraints.copy(minHeight = 0, maxHeight = Constraints.Infinity)
        val placeables = measurables.map { it.measure(loose) }
        val gap = line.toInt().coerceAtLeast(1)
        val visible = placeables.filter { it.height > 0 }
        val height = visible.sumOf { it.height } + gap * (visible.size - 1).coerceAtLeast(0)
        layout(constraints.maxWidth, height) {
            gaps.clear()
            var y = 0
            visible.forEachIndexed { index, p ->
                if (index > 0) {
                    gaps.add(y)
                    y += gap
                }
                p.placeRelative(0, y)
                y += p.height
            }
        }
    }
}

/** 왼쪽 색 칸 아이콘(44) */
@Composable
fun V3IconTile(icon: ImageVector, tint: V3Tint, modifier: Modifier = Modifier, size: androidx.compose.ui.unit.Dp = 44.dp) {
    Box(
        modifier.size(size).clip(RoundedCornerShape(size * .32f)).background(tint.face()),
        contentAlignment = Alignment.Center,
    ) {
        Icon(icon, contentDescription = null, tint = tint.tint(), modifier = Modifier.size(size * .52f))
    }
}

@Composable
private fun V3Texts(title: String, description: String?, titleColor: Color, modifier: Modifier = Modifier) {
    val c = StepUpUi.colors
    Column(modifier, verticalArrangement = Arrangement.spacedBy(3.dp)) {
        Text(title, style = runTextStyle(18.sp, titleColor, FontWeight.Bold, 1.3f))
        if (description != null) Text(description, style = runTextStyle(14.sp, c.secondaryLabel, FontWeight.Medium, 1.4f))
    }
}

/** 들어가는 줄 — (아이콘) · 이름 · (값) · ">" */
@Composable
fun V3NavRow(
    title: String,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    value: String? = null,
    description: String? = null,
    danger: Boolean = false,
    enabled: Boolean = true,
    icon: ImageVector? = null,
    tint: V3Tint = V3Tint.Blue,
    chevron: Boolean = true,
) {
    val c = StepUpUi.colors
    Row(
        modifier.fillMaxWidth()
            .feedbackClickable(enabled = enabled, role = Role.Button, onClick = onClick)
            .heightIn(min = if (description != null || icon != null) 72.dp else 62.dp)
            .padding(start = 20.dp, end = 16.dp, top = 12.dp, bottom = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        if (icon != null) V3IconTile(icon, tint)
        V3Texts(
            title, description, if (danger) Color(0xFFE5484D) else if (enabled) c.label else c.tertiaryLabel,
            Modifier.weight(1f),
        )
        if (value != null) {
            Text(
                value, style = runTextStyle(17.sp, c.secondaryLabel, FontWeight.Medium), textAlign = TextAlign.End,
                maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.widthIn(max = 170.dp),
            )
        }
        if (chevron) Icon(Icons.Filled.ChevronRight, contentDescription = null, tint = c.tertiaryLabel, modifier = Modifier.size(24.dp))
    }
}

/** 스위치 줄 — 줄 전체가 한 스위치 */
@Composable
fun V3SwitchRow(
    title: String,
    description: String?,
    checked: Boolean,
    onCheckedChange: (Boolean) -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
) {
    val c = StepUpUi.colors
    Row(
        modifier.fillMaxWidth()
            .toggleable(value = checked, enabled = enabled, role = Role.Switch, onValueChange = onCheckedChange)
            .heightIn(min = if (description != null) 80.dp else 66.dp)
            .padding(start = 20.dp, end = 18.dp, top = 12.dp, bottom = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        V3Texts(title, description, c.label, Modifier.weight(1f))
        V3Switch(checked, enabled)
    }
}

/** 스위치 모양 — 켜짐은 파란 길 · 오른쪽 흰 점, 꺼짐은 회색 길 · 왼쪽 흰 점 */
@Composable
fun V3Switch(checked: Boolean, enabled: Boolean = true) {
    val c = StepUpUi.colors
    val off = if (c.dark) Color(0xFF2A3348) else Color(0xFFD6D9E0)
    val track = if (checked) c.primary else off
    Box(
        Modifier.size(width = 58.dp, height = 34.dp).clip(RoundedCornerShape(50))
            .background(if (enabled) track else track.copy(alpha = 0.45f)).padding(3.dp),
    ) {
        Box(
            Modifier.size(28.dp).align(if (checked) Alignment.CenterEnd else Alignment.CenterStart)
                .background(Color.White, CircleShape),
        )
    }
}

/** 하나만 고르는 줄 — 고른 줄은 파란 동그라미에 체크, 아니면 빈 동그라미 */
@Composable
fun V3ChoiceRow(
    title: String,
    selected: Boolean,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
    description: String? = null,
) {
    val c = StepUpUi.colors
    Row(
        modifier.fillMaxWidth()
            .selectable(selected = selected, role = Role.RadioButton, onClick = onClick)
            .heightIn(min = if (description != null) 78.dp else 66.dp)
            .padding(start = 20.dp, end = 18.dp, top = 12.dp, bottom = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        V3Texts(title, description, c.label, Modifier.weight(1f))
        V3Check(selected)
    }
}

@Composable
fun V3Check(selected: Boolean) {
    val c = StepUpUi.colors
    Box(
        Modifier.size(30.dp).clip(CircleShape)
            .then(if (selected) Modifier.background(c.primary) else Modifier.border(2.dp, if (c.dark) Color(0xFF3A4257) else Color(0xFFD3D7DF), CircleShape)),
        contentAlignment = Alignment.Center,
    ) {
        if (selected) Icon(Icons.Filled.Check, contentDescription = null, tint = Color.White, modifier = Modifier.size(19.dp))
    }
}

/** 상태 줄 — 앱 안의 스위치가 아니다. 상태는 칩 글자로(허용됨 · 정확한 위치 초록, 허용 안 됨 주황) */
@Composable
fun V3StatusRow(
    title: String,
    description: String?,
    status: String,
    modifier: Modifier = Modifier,
    strong: Boolean = true,
) {
    Row(
        modifier.fillMaxWidth().semantics(mergeDescendants = true) {}
            .heightIn(min = if (description != null) 80.dp else 64.dp)
            .padding(start = 20.dp, end = 18.dp, top = 12.dp, bottom = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        V3Texts(title, description, StepUpUi.colors.label, Modifier.weight(1f))
        V3Chip(status, if (strong) V3Tint.Green else V3Tint.Amber)
    }
}

/** 작은 칩 — 연한 면 · 진한 글자 */
@Composable
fun V3Chip(text: String, tint: V3Tint, modifier: Modifier = Modifier) {
    Box(
        modifier.clip(RoundedCornerShape(50)).background(tint.face()).padding(horizontal = 14.dp, vertical = 7.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(text, style = runTextStyle(15.sp, tint.tint(), FontWeight.Bold), maxLines = 1)
    }
}

/** 파란 테두리 넓은 버튼(보조 행동 — "휴대폰 설정 열기" · "효과 미리 듣기" · "로그아웃") */
@Composable
fun V3OutlinedButton(text: String, onClick: () -> Unit, modifier: Modifier = Modifier, enabled: Boolean = true) {
    val c = StepUpUi.colors
    val shape = RoundedCornerShape(50)
    Box(
        modifier.fillMaxWidth().heightIn(min = 60.dp).clip(shape).background(v3Face(), shape)
            .border(2.dp, if (enabled) c.primary else c.separator, shape)
            .feedbackClickable(enabled = enabled, role = Role.Button, onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        Text(text, style = runTextStyle(18.sp, if (enabled) c.accentText else c.tertiaryLabel, FontWeight.Bold))
    }
}

/** 파란 빗금 카드의 면 — 두 테마 모두 같은 파랑(흰 글자) */
val StripeBlue = Color(0xFF2453E6)
val StripeLabel = Color(0xFFD5E0FF)

/** 파란 빗금 카드 — 지금까지 달린 거리 · 가진 SUP · 이번 주 코드. 안 글자는 흰색 */
@Composable
fun StripedBlueCard(
    modifier: Modifier = Modifier,
    color: Color = StripeBlue,
    content: @Composable androidx.compose.foundation.layout.BoxScope.() -> Unit,
) {
    val shape = RoundedCornerShape(30.dp)
    Box(
        modifier.fillMaxWidth().clip(shape).background(color, shape).drawWithContent {
            val step = 46.dp.toPx()
            val band = 20.dp.toPx()
            val stripe = Color.White.copy(alpha = .07f)
            var x = -size.height
            while (x < size.width + size.height) {
                val path = androidx.compose.ui.graphics.Path().apply {
                    moveTo(x, size.height)
                    lineTo(x + band, size.height)
                    lineTo(x + band + size.height * .45f, 0f)
                    lineTo(x + size.height * .45f, 0f)
                    close()
                }
                drawPath(path, stripe)
                x += step
            }
            drawContent()
        },
        content = content,
    )
}

/** 숫자(Saira) 뒤 작은 한글 단위 — "42.3 km" · "18 번". 단위가 비면 숫자만 */
@Composable
fun V3Number(
    value: String,
    unit: String?,
    color: Color,
    unitColor: Color,
    size: androidx.compose.ui.unit.TextUnit,
    unitSize: androidx.compose.ui.unit.TextUnit,
    modifier: Modifier = Modifier,
    valueModifier: Modifier = Modifier,
    fit: Boolean = false,
) {
    if (fit) {
        // 칸보다 길면(긴 누적 거리 · 큰 글씨 · 좁은 폰) 숫자와 단위를 함께 줄여 다 보인다 — 예전엔 숫자가 잘리고 단위가 밀려 사라졌다
        com.stepup.android.ui.components.FitNumberRow(
            value, StepUpUi.type.numberStat.copy(fontSize = size, lineHeight = size * 1.02f, color = color),
            unit, runTextStyle(unitSize, unitColor, FontWeight.SemiBold), modifier = modifier, valueModifier = valueModifier,
        )
        return
    }
    Row(modifier, verticalAlignment = Alignment.Bottom) {
        Text(
            value, style = StepUpUi.type.numberStat.copy(fontSize = size, lineHeight = size * 1.02f), color = color,
            maxLines = 1, softWrap = false, modifier = Modifier.alignByBaseline().then(valueModifier),
        )
        if (!unit.isNullOrBlank()) {
            Text(
                unit, style = runTextStyle(unitSize, unitColor, FontWeight.SemiBold), maxLines = 1,
                modifier = Modifier.alignByBaseline().padding(start = 4.dp),
            )
        }
    }
}

/**
 * 달리는 스댕이 그림 카드 — 설정 화면 아래 빈 곳을 채운다(장식 — 읽지 않는다). 밝은 테마는 낮 트랙, 어두운 테마는 밤.
 * 원본(세로 그림)에서 스댕이 둘레를 [ratio](가로 ÷ 세로)로 잘라 쓴다.
 */
@Composable
fun PupSceneCard(modifier: Modifier = Modifier, ratio: Float = .92f) {
    val bitmap = androidx.compose.ui.graphics.ImageBitmap.imageResource(
        if (StepUpUi.colors.dark) Res.drawable.home_pup_night else Res.drawable.home_pup_track,
    )
    val painter = remember(bitmap, ratio) {
        val w = bitmap.width
        val h = (w / ratio).toInt().coerceAtMost(bitmap.height)
        val y = (bitmap.height * .56f - h / 2f).toInt().coerceIn(0, bitmap.height - h)
        BitmapPainter(bitmap, IntOffset(0, y), IntSize(w, h))
    }
    Image(
        painter, contentDescription = null, contentScale = ContentScale.Crop,
        modifier = modifier.fillMaxWidth().aspectRatio(ratio).clip(RoundedCornerShape(V3Radius)).testTag("settings-pup-scene"),
    )
}
