package com.stepup.android.ui.screens.gacha

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.lerp
import androidx.compose.ui.platform.testTag
import com.stepup.android.domain.ShoeTier
import com.stepup.android.ui.experience.LocalMotion
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin
import kotlin.random.Random

/*
 * 뽑기 결과의 "빵빠레"(2026-12-02 사용자 "결과 바탕이 너무 밋밋하다"). 남색 바탕 위에
 *  - 등급 색이 섞인 가운데 빛 · 천천히 도는 빛줄기(등급이 높을수록 줄기가 많고 밝다),
 *  - 처음 한 번 하얗게 번쩍임 + 가운데에서 터지는 종이 꽃가루(등급이 높을수록 많고 오래, 색이 많다),
 *  - 레전더리부터는 반짝이는 별이 계속.
 * 동작 줄이기(또는 화면 확인 캡처)면 아무것도 움직이지 않는다 — 빛 · 줄기는 멈춘 채, 꽃가루는 터지는 도중의 한 장면으로.
 * 숫자 · 결과는 건드리지 않는다(그림만).
 */

/** 등급마다의 세기 — 줄기 수 · 밝기 · 꽃가루 수 · 터지는 시간 · 색 */
internal data class Fanfare(
    val rays: Int,
    val rayAlpha: Float,
    val confetti: Int,
    val burstMs: Int,
    val glow: Color,
    val colors: List<Color>,
    val stars: Int,
    val spinMs: Int,
)

internal fun fanfareOf(tier: ShoeTier): Fanfare = when (tier) {
    ShoeTier.COMMON -> Fanfare(
        14, .07f, 30, 1_500, Color(0xFF6F86E8),
        listOf(Color(0xFFFFFFFF), Color(0xFF9CC4FF), Color(0xFFFFE27A)), stars = 0, spinMs = 60_000,
    )
    ShoeTier.RARE -> Fanfare(
        18, .10f, 54, 1_900, Color(0xFF4F7BFF),
        listOf(Color(0xFFFFFFFF), Color(0xFF5FA8FF), Color(0xFF7BE3FF), Color(0xFFFFD45A)), stars = 0, spinMs = 50_000,
    )
    ShoeTier.EPIC -> Fanfare(
        22, .13f, 80, 2_500, Color(0xFF9B7BFF),
        listOf(Color(0xFFFFFFFF), Color(0xFFB79BFF), Color(0xFFFF7AC8), Color(0xFF7BE3FF), Color(0xFFFFD45A)), stars = 6, spinMs = 40_000,
    )
    ShoeTier.LEGENDARY -> Fanfare(
        26, .16f, 110, 3_100, Color(0xFFFFB238),
        listOf(Color(0xFFFFFFFF), Color(0xFFFFD45A), Color(0xFFFF9F2E), Color(0xFFFF7AC8), Color(0xFF7BE3FF)), stars = 12, spinMs = 32_000,
    )
    ShoeTier.REDLINE -> Fanfare(
        28, .17f, 120, 3_300, Color(0xFFFF5A5F),
        listOf(Color(0xFFFFFFFF), Color(0xFFFF5A5F), Color(0xFFFFD45A), Color(0xFFFF9F2E), Color(0xFFB79BFF)), stars = 14, spinMs = 28_000,
    )
    // 피니시 등급 색은 검정에 가깝다 — 빛은 무지개로
    ShoeTier.FINISH -> Fanfare(
        32, .18f, 140, 3_700, Color(0xFF6FFFE0),
        listOf(
            Color(0xFFFFFFFF), Color(0xFFFF5A5F), Color(0xFFFFD45A), Color(0xFF6FFFA0), Color(0xFF5FA8FF), Color(0xFFB79BFF),
        ),
        stars = 18, spinMs = 24_000,
    )
}

/** 꽃가루가 멈춰 보이는 자리(동작 줄이기 · 캡처) — 막 퍼진 뒤 */
private const val FROZEN_AT = 0.38f

/**
 * 결과 화면 바탕 전체. [animate] 가 false 이거나 동작 줄이기면 멈춘 그림이다.
 * [key] 가 바뀌면(새 결과) 꽃가루가 다시 터진다.
 */
@Composable
internal fun DrawFanfare(tier: ShoeTier, modifier: Modifier = Modifier, animate: Boolean = true, key: Any? = null, centerY: Float = .45f) {
    val f = remember(tier) { fanfareOf(tier) }
    val moving = animate && LocalMotion.current.decorative
    val burst = remember(key, moving) { Animatable(if (moving) 0f else FROZEN_AT) }
    LaunchedEffect(key, moving) {
        if (moving) {
            burst.snapTo(0f)
            burst.animateTo(1f, tween(f.burstMs, easing = LinearEasing))
        }
    }
    val spin: Float
    val pulse: Float
    val twinkle: Float
    if (moving) {
        val loop = rememberInfiniteTransition(label = "fanfare")
        spin = loop.animateFloat(0f, 360f, infiniteRepeatable(tween(f.spinMs, easing = LinearEasing)), label = "fanfare-spin").value
        pulse = loop.animateFloat(.86f, 1f, infiniteRepeatable(tween(1_400), RepeatMode.Reverse), label = "fanfare-pulse").value
        twinkle = loop.animateFloat(0f, 1f, infiniteRepeatable(tween(2_200, easing = LinearEasing)), label = "fanfare-twinkle").value
    } else {
        spin = 0f
        pulse = 1f
        twinkle = .3f
    }
    val particles = remember(tier) { confettiOf(tier, f) }
    val stars = remember(tier) { starsOf(tier, f.stars) }
    Canvas(modifier.testTag("draw-fanfare")) {
        val center = Offset(size.width / 2f, size.height * centerY)
        // 바탕 — 남색에 등급 빛을 섞은 가운데 빛
        drawRect(
            Brush.radialGradient(
                listOf(lerp(Color(0xFF3A4FC8), f.glow, .45f), ResultNavy, ResultNavyDeep),
                center, size.maxDimension * .78f,
            ),
        )
        rays(center, f, spin)
        // 신발 뒤의 둥근 빛
        drawCircle(
            Brush.radialGradient(
                listOf(f.glow.copy(alpha = .55f * pulse), f.glow.copy(alpha = .18f * pulse), Color.Transparent),
                center, size.minDimension * .62f,
            ),
            radius = size.minDimension * .62f, center = center,
        )
        // 처음 번쩍임
        val flash = (1f - burst.value / .18f).coerceIn(0f, 1f)
        if (flash > 0f) {
            drawCircle(
                Brush.radialGradient(listOf(Color.White.copy(alpha = .75f * flash), Color.Transparent), center, size.maxDimension * .7f),
                radius = size.maxDimension * .7f, center = center,
            )
        }
        stars.forEach { s -> star(s, twinkle) }
        confetti(center, particles, burst.value)
    }
}

private fun DrawScope.rays(center: Offset, f: Fanfare, spin: Float) {
    val reach = size.maxDimension * 1.2f
    val path = Path()
    val n = f.rays
    val start = (spin * PI / 180).toFloat()
    for (i in 0 until n) {
        val a0 = start + (i * 2 * PI / n).toFloat()
        val a1 = a0 + (PI / n).toFloat()
        path.moveTo(center.x, center.y)
        path.lineTo(center.x + reach * cos(a0), center.y + reach * sin(a0))
        path.lineTo(center.x + reach * cos(a1), center.y + reach * sin(a1))
        path.close()
    }
    drawPath(
        path,
        Brush.radialGradient(
            // 가운데서 밝고 가장자리로 갈수록 사라진다 — 위 이름 · 아래 능력치 글이 줄기에 묻히지 않게
            listOf(Color.White.copy(alpha = f.rayAlpha * 1.6f), Color.White.copy(alpha = f.rayAlpha * .55f), Color.Transparent),
            center, size.maxDimension * .5f,
        ),
    )
}

/** 꽃가루 한 조각 — 나아갈 방향 · 빠르기 · 크기 · 돌기 · 색 · 모양(띠 / 동그라미) */
private class Piece(
    val dx: Float, val dy: Float, val speed: Float, val w: Float, val h: Float,
    val spin0: Float, val spinRate: Float, val color: Color, val round: Boolean, val delay: Float,
)

private fun confettiOf(tier: ShoeTier, f: Fanfare): List<Piece> {
    val r = Random(7_919 + tier.ordinal * 101)
    return List(f.confetti) { i ->
        // 위쪽으로 더 많이 — 위 반원 70%, 나머지는 옆 · 아래
        val angle = if (r.nextFloat() < .7f) (PI + r.nextDouble() * PI) else (r.nextDouble() * PI)
        Piece(
            dx = cos(angle).toFloat(), dy = sin(angle).toFloat(),
            speed = .35f + r.nextFloat() * .55f,
            w = 5f + r.nextFloat() * 6f, h = 2.5f + r.nextFloat() * 3f,
            spin0 = r.nextFloat() * 360f, spinRate = (r.nextFloat() - .5f) * 1_440f,
            color = f.colors[i % f.colors.size], round = r.nextFloat() < .25f,
            delay = if (i % 3 == 0) r.nextFloat() * .18f else 0f,
        )
    }
}

private fun DrawScope.confetti(center: Offset, pieces: List<Piece>, t0: Float) {
    if (t0 >= 1f) return
    val reach = size.minDimension * .95f
    val gravity = size.height * .55f
    val unit = density
    pieces.forEach { p ->
        val t = ((t0 - p.delay) / (1f - p.delay)).coerceIn(0f, 1f)
        if (t <= 0f) return@forEach
        val travel = 1f - (1f - t) * (1f - t) * (1f - t)
        val x = center.x + p.dx * p.speed * reach * travel
        val y = center.y + p.dy * p.speed * reach * travel + gravity * t * t
        val alpha = if (t > .7f) (1f - (t - .7f) / .3f) else 1f
        val c = p.color.copy(alpha = alpha.coerceIn(0f, 1f))
        if (p.round) {
            drawCircle(c, radius = p.h * unit * .9f, center = Offset(x, y))
        } else {
            rotate(p.spin0 + p.spinRate * t, Offset(x, y)) {
                // 띠가 뒤집히듯 — 세로 폭이 돌며 줄었다 늘었다
                val flip = kotlin.math.abs(cos((p.spin0 + p.spinRate * t) * PI / 90)).toFloat().coerceAtLeast(.25f)
                val w = p.w * unit
                val h = p.h * unit * flip
                drawRect(c, Offset(x - w / 2, y - h / 2), Size(w, h))
            }
        }
    }
}

/** 반짝이는 별(레전더리부터) — 자리 · 크기 · 깜빡임 어긋남 */
private class Star(val x: Float, val y: Float, val r: Float, val phase: Float)

private fun starsOf(tier: ShoeTier, n: Int): List<Star> {
    val rnd = Random(4_243 + tier.ordinal * 17)
    return List(n) { Star(rnd.nextFloat(), .08f + rnd.nextFloat() * .7f, 3f + rnd.nextFloat() * 4f, rnd.nextFloat()) }
}

private fun DrawScope.star(s: Star, twinkle: Float) {
    val v = ((twinkle + s.phase) % 1f)
    val a = (1f - kotlin.math.abs(v * 2f - 1f)).coerceIn(0f, 1f)
    if (a <= .05f) return
    val c = Offset(s.x * size.width, s.y * size.height)
    val r = s.r * density * (.6f + .4f * a)
    val color = Color.White.copy(alpha = .9f * a)
    // 네 갈래 반짝임
    val path = Path().apply {
        moveTo(c.x, c.y - r * 2.2f)
        lineTo(c.x + r * .35f, c.y - r * .35f)
        lineTo(c.x + r * 2.2f, c.y)
        lineTo(c.x + r * .35f, c.y + r * .35f)
        lineTo(c.x, c.y + r * 2.2f)
        lineTo(c.x - r * .35f, c.y + r * .35f)
        lineTo(c.x - r * 2.2f, c.y)
        lineTo(c.x - r * .35f, c.y - r * .35f)
        close()
    }
    drawPath(path, color)
}
