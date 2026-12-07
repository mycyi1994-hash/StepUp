package com.stepup.android.ui.components

import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.layout.FirstBaseline
import androidx.compose.ui.layout.LastBaseline
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import kotlin.math.ceil
import kotlin.math.roundToInt

/**
 * 큰 숫자 + 단위 한 줄(예: "1,234.5 km") — 칸보다 길면 숫자 · 단위를 함께 줄여 늘 다 보인다(2026-12-02 사용자 "내 정보에서 나오는 km 수가 잘려 보이네").
 * 예전에는 숫자가 칸 끝에서 잘리고 단위가 밀려 사라지거나(한 줄 · 줄바꿈 없음), 숫자가 두 줄로 갈라졌다. 큰 글씨(1.3 · 2배) · 좁은 폰에서도 같다.
 *
 * 글은 제 크기로 한 번 재고(폭 제한 없이 — 잘리지 않는다), 칸보다 넓으면 그린 것을 같은 비율로 줄여 놓는다. 숫자와 단위는 같은 밑줄(baseline)에 놓고,
 * 줄인 밑줄을 밖으로 알려 옆 글과 줄을 맞출 수 있다. [minScale] 아래로는 줄이지 않는다(그보다 긴 값은 없다고 본다).
 */
@Composable
fun FitNumberRow(
    value: String,
    valueStyle: TextStyle,
    unit: String?,
    unitStyle: TextStyle,
    modifier: Modifier = Modifier,
    gap: Dp = 4.dp,
    minScale: Float = 0.3f,
    valueModifier: Modifier = Modifier,
) {
    val hasUnit = !unit.isNullOrBlank()
    Layout(
        content = {
            Text(value, style = valueStyle, maxLines = 1, softWrap = false, modifier = valueModifier)
            if (hasUnit) Text(unit.orEmpty(), style = unitStyle, maxLines = 1, softWrap = false)
        },
        modifier = modifier,
    ) { measurables, constraints ->
        val placeables = measurables.map { it.measure(Constraints()) }
        val number = placeables[0]
        val tail = placeables.getOrNull(1)
        val gapPx = if (tail != null) gap.roundToPx() else 0
        fun base(p: androidx.compose.ui.layout.Placeable) = p[FirstBaseline].takeIf { it != androidx.compose.ui.layout.AlignmentLine.Unspecified } ?: p.height
        val baseline = maxOf(base(number), tail?.let(::base) ?: 0)
        val numberTop = baseline - base(number)
        val tailTop = tail?.let { baseline - base(it) } ?: 0
        val fullWidth = number.width + gapPx + (tail?.width ?: 0)
        val fullHeight = maxOf(numberTop + number.height, tail?.let { tailTop + it.height } ?: 0)
        val scale = if (constraints.hasBoundedWidth && fullWidth > constraints.maxWidth && fullWidth > 0) {
            (constraints.maxWidth.toFloat() / fullWidth).coerceIn(minScale, 1f)
        } else {
            1f
        }
        val width = ceil(fullWidth * scale).toInt().coerceIn(constraints.minWidth, constraints.maxWidth)
        val height = ceil(fullHeight * scale).toInt().coerceIn(constraints.minHeight, constraints.maxHeight)
        val scaledBaseline = (baseline * scale).roundToInt()
        layout(width, height, mapOf(FirstBaseline to scaledBaseline, LastBaseline to scaledBaseline)) {
            val shrink: androidx.compose.ui.graphics.GraphicsLayerScope.() -> Unit = {
                scaleX = scale
                scaleY = scale
                transformOrigin = TransformOrigin(0f, 0f)
            }
            number.placeWithLayer(0, (numberTop * scale).roundToInt(), layerBlock = shrink)
            tail?.placeWithLayer(((number.width + gapPx) * scale).roundToInt(), (tailTop * scale).roundToInt(), layerBlock = shrink)
        }
    }
}
