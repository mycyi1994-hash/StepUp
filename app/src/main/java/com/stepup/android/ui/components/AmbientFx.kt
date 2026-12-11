package com.stepup.android.ui.components

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.runtime.Composable
import androidx.compose.runtime.State
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.DrawScope
import com.stepup.android.ui.experience.LocalMotion
import kotlin.math.sqrt

/*
 * 배경 장식 움직임(2026-12-11 사용자 "배경들이 애니메이션이 없어서 밋밋하다" → 시안 캔버스에서 고른 안).
 * 홈 맨 위 카드 · 번개러닝 파란 카드 · 스댕이 배너 · 준비 중 팝업 · 뽑기 무대가 쓴다.
 * - 모션 줄이기(앱 설정 · 기기 애니메이션 끔)거나 앱이 뒤에 있으면 움직이지 않는다([ambientOn] — LocalMotion.decorative).
 * - 무한 반복은 rememberInfiniteTransition 으로만 — 화면을 벗어나면 함께 멈추고, 화면 검사의 기다림을 막지 않는다.
 * - 움직임은 그림 · 카드 바탕에만. 글 · 버튼 · 누르는 곳은 그대로다.
 */

/** 장식 움직임을 켤지 — 모션 줄이기 · 앱이 뒤에 있으면 false */
@Composable
fun ambientOn(): Boolean = LocalMotion.current.decorative

private val Still: State<Float> = mutableFloatStateOf(0f)

/**
 * 0 → 1 을 [periodMs] 마다 되풀이하는 시계. 꺼져 있으면([on] false) 늘 0 인 값을 돌려준다(시계를 만들지 않는다).
 * 값은 State 로 넘긴다 — 그리는 곳(drawBehind · graphicsLayer)에서 읽으면 다시 짜지 않고 다시 그리기만 한다
 */
@Composable
fun ambientClock(on: Boolean, periodMs: Int, label: String): State<Float> {
    if (!on) return Still
    val t = rememberInfiniteTransition(label = label)
    return t.animateFloat(
        initialValue = 0f, targetValue = 1f,
        animationSpec = infiniteRepeatable(tween(periodMs, easing = LinearEasing), RepeatMode.Restart),
        label = label,
    )
}

/** [from] ↔ [to] 사이를 [periodMs] 동안 오갔다 돌아오는 값(숨 쉬기). 꺼져 있으면 [from] */
@Composable
fun ambientBreath(on: Boolean, periodMs: Int, label: String, from: Float = 0f, to: Float = 1f): State<Float> {
    if (!on) return remember(from) { mutableFloatStateOf(from) }
    val t = rememberInfiniteTransition(label = label)
    return t.animateFloat(
        initialValue = from, targetValue = to,
        animationSpec = infiniteRepeatable(tween(periodMs), RepeatMode.Reverse),
        label = label,
    )
}

/**
 * 빛 훑기 — 비스듬한 빛 띠가 [periodMs] 의 앞 [activeShare] 동안 왼쪽에서 오른쪽으로 지나가고, 나머지는 쉰다.
 * 내용 위에 그린다(글도 살짝 밝아진다 — 시안 그대로)
 */
@Composable
fun Modifier.ambientSweep(
    on: Boolean,
    periodMs: Int = 3_400,
    color: Color = Color.White.copy(alpha = .32f),
    activeShare: Float = .55f,
): Modifier {
    if (!on) return this
    val clock = ambientClock(true, periodMs, "sweep")
    return drawWithContent {
        drawContent()
        drawSweep(clock.value / activeShare, color)
    }
}

/** 빛 띠 하나 — [phase] 0 ~ 1 에서 왼쪽 밖 → 오른쪽 밖. 1 을 넘으면 그리지 않는다 */
fun DrawScope.drawSweep(phase: Float, color: Color) {
    if (phase !in 0f..1f) return
    val band = size.width * .18f
    val cx = -band * 2 + (size.width + band * 4) * phase
    // 띠의 방향(살짝 기운 세로 띠) — 빛은 이 방향을 따라 짙어졌다 옅어진다
    val dx = 1f
    val dy = .36f
    val n = sqrt(dx * dx + dy * dy)
    val c = Offset(cx, size.height / 2f)
    val d = Offset(dx / n * band, dy / n * band)
    drawRect(Brush.linearGradient(listOf(Color.Transparent, color, Color.Transparent), start = c - d, end = c + d))
}
