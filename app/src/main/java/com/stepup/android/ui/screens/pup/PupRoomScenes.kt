package com.stepup.android.ui.screens.pup

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathOperation
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.stepup.android.R
import com.stepup.android.ui.screens.pup.anim.PupFxLottie
import kotlinx.coroutines.delay

/*
 * 키우기 방의 작은 장면들(기획서 9장 · 14.12 · 23장):
 * - 같이 산책(P-16): 2단계 walked, 3단계부터 러닝이면 zoom(하트 fx_heart_rise), 걷기면 walked — 끝나면 방 바닥에 발자국(fx_paw_print). walked 는 하트 없음.
 * - 게이지 50%(1-b): 1단계 yawn, 2단계 teeth, 3 · 5 · 7단계 bark, 4 · 6단계 proud — 말풍선과 함께 한 번(pup_half_seen).
 * - 밤(P-15): 잠자리(방 그림의 바구니)로 가서 sleep → sleep_loop, 창 쪽에 달.
 */
internal object PupScene {
    /** 같이 산책 클립 */
    val WALK = setOf("walked", "zoom")

    /** 끝 프레임에서 끝내는 장면 클립(같이 산책 · 50%) */
    val CLIPS = WALK + setOf("yawn", "teeth", "bark", "proud")

    /** 장면 클립이 끝 신호를 주지 않을 때(그림을 아직 받지 못함) 끝내는 시간 */
    const val MAX_MS = 6_000L

    /** 같이 산책 클립 — 1단계는 연출 없음(9장 「2단계 이상」) */
    fun walkClip(stage: Int, run: Boolean): String? = when {
        stage < 2 -> null
        stage == 2 -> "walked"
        run -> "zoom"
        else -> "walked"
    }

    /** 50% 장면 클립(23장 표) */
    fun halfClip(stage: Int): String = when (stage.coerceIn(1, 7)) {
        1 -> "yawn"
        2 -> "teeth"
        4, 6 -> "proud"
        else -> "bark"
    }

    fun halfLine(stage: Int): Int = when (halfClip(stage)) {
        "yawn" -> R.string.pup_half_yawn
        "teeth" -> R.string.pup_half_teeth
        "proud" -> R.string.pup_half_proud
        else -> R.string.pup_half_bark
    }
}

/** 밤 잠자리 — 방 그림에 그려진 바구니 자리(412 판, 발 x · y, 크기). 잠자리가 없는 방은 러그 제자리(null) */
@Immutable
internal data class PupBed(val x: Float, val y: Float, val scale: Float) {
    companion object {
        fun of(stage: Int): PupBed? = when (stage.coerceIn(1, 7)) {
            1 -> PupBed(64f, 452f, .8f)
            4 -> PupBed(117f, 455f, .8f)
            else -> null
        }
    }
}

/** 강아지 로티 상자를 잠자리로 옮긴다(발을 기준으로 줄이고 옮김) */
internal fun Modifier.pupInBed(stage: Int): Modifier {
    val bed = PupBed.of(stage) ?: return this
    val g = PupStageGeo.of(stage)
    return graphicsLayer {
        transformOrigin = TransformOrigin((g.footX - g.left) / g.lottie, (g.footY - g.top) / g.lottie)
        scaleX = bed.scale; scaleY = bed.scale
        translationX = (bed.x - g.footX).dp.toPx()
        translationY = (bed.y - g.footY).dp.toPx()
    }
}

/** 같이 산책 효과 — 달려 들어올 때 하트, 끝나면 바닥 발자국 셋(차례로 찍힘) */
@Composable
internal fun PupSceneFx(stage: Int, shift: Dp, hearts: Boolean, paws: Boolean, onPawsEnd: () -> Unit) {
    val g = PupStageGeo.of(stage)
    if (hearts) {
        Box(Modifier.offset(x = shift + (g.footX - 60f).dp, y = (g.footY - g.poseH - 110f).dp).size(120.dp, 160.dp).testTag("pup-fx-hearts")) {
            PupFxLottie("fx_heart_rise", Modifier.size(120.dp, 160.dp))
        }
    }
    if (paws) {
        val end by rememberUpdatedState(onPawsEnd)
        var shown by remember { mutableIntStateOf(0) }
        LaunchedEffect(Unit) {
            repeat(PAWS.size) { shown = it + 1; delay(260) }
            delay(1_800)
            end()
        }
        PAWS.take(shown).forEachIndexed { i, (dx, dy) ->
            Box(Modifier.offset(x = shift + (g.footX + dx - 17f).dp, y = (g.footY + dy - 17f).dp).size(34.dp).testTag("pup-fx-paw-$i")) {
                PupFxLottie("fx_paw_print", Modifier.size(34.dp))
            }
        }
    }
}

/** 발자국 자리(발에서 문 쪽으로) */
private val PAWS = listOf(-78f to 8f, -128f to 18f, -178f to 10f)

/** 밤 달(P-15 · P-16 밤) — 방 위 창 쪽, 밤 막을 받지 않는다 */
@Composable
internal fun PupMoon(shift: Dp) {
    Canvas(Modifier.offset(x = shift + 356.dp, y = 192.dp).size(30.dp).testTag("pup-moon")) {
        val r = size.minDimension * .34f
        val c = Offset(size.width * .42f, size.height * .5f)
        val moon = Path().apply { addOval(Rect(c, r)) }
        val bite = Path().apply { addOval(Rect(Offset(c.x + r * .55f, c.y - r * .35f), r * .9f)) }
        drawPath(Path.combine(PathOperation.Difference, moon, bite), MoonYellow)
        // 작은 별
        val s = Offset(size.width * .86f, size.height * .16f)
        val k = size.minDimension * .09f
        val star = Path().apply {
            moveTo(s.x, s.y - k); lineTo(s.x + k * .3f, s.y - k * .3f); lineTo(s.x + k, s.y); lineTo(s.x + k * .3f, s.y + k * .3f)
            lineTo(s.x, s.y + k); lineTo(s.x - k * .3f, s.y + k * .3f); lineTo(s.x - k, s.y); lineTo(s.x - k * .3f, s.y - k * .3f); close()
        }
        drawPath(star, MoonYellow)
    }
}

private val MoonYellow = Color(0xFFFFD866)
