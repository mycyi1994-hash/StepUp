package com.stepup.android.ui.screens.pup.sound

// 장 번호 대응(기획서 31.19 머리와 같음): 주석의 원본 5장 = 기획서 31.5, 9장 = 31.9, 13장 = 31.19, 2.x = 31.2.x, 16장 R1 = 29장 S8, 16장 W1 = 29장 S10, spec_patch = 기획서 9장과 23장
// 스댕이 방 움직임 값. 값은 docs/pup14/sound_motion/motion.json과 같게 유지
// 넘치는 움직임(pop, play)은 스댕이 몸, 놓은 물건, 받은 칸, 선물 상자에만. 시트, 탭, 목록, 글자, 버튼은 ui

import android.animation.ValueAnimator
import android.view.animation.PathInterpolator
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.AnimationVector1D
import androidx.compose.animation.core.CubicBezierEasing
import androidx.compose.animation.core.SpringSpec
import androidx.compose.animation.core.spring
import com.airbnb.lottie.LottieAnimationView
import com.airbnb.lottie.LottieProperty
import com.airbnb.lottie.model.KeyPath
import com.airbnb.lottie.value.LottieFrameInfo
import com.airbnb.lottie.value.LottieValueCallback
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlin.math.roundToInt

object PupMotion {
    val Standard = CubicBezierEasing(0.2f, 0f, 0f, 1f)        // 게이지, 칸 채움
    val Decel = CubicBezierEasing(0f, 0f, 0f, 1f)             // 숫자 오름
    val Accel = CubicBezierEasing(0.3f, 0f, 1f, 1f)           // 누름, 사라짐
    val EmphDecel = CubicBezierEasing(0.05f, 0.7f, 0.1f, 1f)  // 시트 열림, 팝업, 무대 열림
    val EmphAccel = CubicBezierEasing(0.3f, 0f, 0.8f, 0.15f)  // 시트 닫힘, 무대 닫힘, 카드 앨범으로
    val HopUp = CubicBezierEasing(0.15f, 0.6f, 0.35f, 1f)
    val HopDown = CubicBezierEasing(0.55f, 0f, 0.85f, 0.4f)
    val Toss = CubicBezierEasing(0.3f, 0f, 0.2f, 1f)          // 사료와 공이 칸으로(수평). 수직은 2차 베지어 80dp
    val Unwind = CubicBezierEasing(0.25f, 0.46f, 0.45f, 0.94f) // 밤 느려짐

    fun <T> pop(): SpringSpec<T> = spring(dampingRatio = 0.5f, stiffness = 600f)     // 넘침 16.3%
    fun <T> play(): SpringSpec<T> = spring(dampingRatio = 0.65f, stiffness = 300f)   // 넘침 6.8%, 첫 닿음 173ms
    fun <T> title(): SpringSpec<T> = spring(dampingRatio = 0.6f, stiffness = 800f)   // 넘침 9.5%
    fun <T> soft(): SpringSpec<T> = spring(dampingRatio = 0.75f, stiffness = 200f)   // 넘침 2.8%
    fun <T> ui(): SpringSpec<T> = spring(dampingRatio = 0.9f, stiffness = 700f)      // 넘침 0.2%

    fun <T> body(level: Int): SpringSpec<T> = when (level) {
        0, 1 -> soft()
        2 -> spring(0.6f, 400f)
        3 -> spring(0.55f, 500f)
        4, 5 -> pop()
        else -> spring(0.45f, 700f)
    }

    object Ms {
        const val PRESS_DOWN = 90; const val FADE_SHORT = 150; const val FADE_MEDIUM = 200
        const val BUBBLE_IN = 180; const val BUBBLE_OUT = 150; const val CLIP_CROSS = 120
        const val STAGE_IN = 400; const val STAGE_OUT = 300; const val NIGHT = 1200; const val NIGHT_SLOW = 3000
        const val SHEET_IN = 320; const val SHEET_OUT = 240; const val POPUP_IN = 280; const val POPUP_OUT = 180
        const val FLY = 450; const val GAUGE = 600; const val LEVEL_CROSS = 200; const val CARD_UP = 320
        fun countUp(n: Int) = minOf(400 + 30 * n, 700)
    }

    // View 쪽 같은 값
    fun interp(e: FloatArray) = PathInterpolator(e[0], e[1], e[2], e[3])
    val UNWIND = floatArrayOf(0.25f, 0.46f, 0.45f, 0.94f)
}

/** 받은 칸 도착 펄스: 1.08로 pop(약 148ms에 꼭대기 1.093, 받기 소리 둘째 종 140ms와 겹침), 꼭대기에서 1로 ui */
suspend fun Animatable<Float, AnimationVector1D>.arrivePulse() = coroutineScope {
    launch { animateTo(1.08f, PupMotion.pop()) }
    delay(148)
    animateTo(1f, PupMotion.ui())          // 앞 animateTo를 끊고 속도를 이어 받음
}

/** 밤: 대기 클립 재생 속도 1.0 -> 0.85, 3000ms */
fun LottieAnimationView.slowForNight(to: Float = 0.85f) = ValueAnimator.ofFloat(speed, to).apply {
    duration = PupMotion.Ms.NIGHT_SLOW.toLong()
    interpolator = PupMotion.interp(PupMotion.UNWIND)
    addUpdateListener { speed = it.animatedValue as Float }
    start()
}

/** 효과 로티 색: 파일 하나에 라이트 값으로 그리고, 다크는 KeyPath로 색과 불투명도 배율만 바꿈 */
class ScaledOpacity(private val k: Float) : LottieValueCallback<Int>() {
    override fun getValue(frameInfo: LottieFrameInfo<Int>): Int {
        val s = frameInfo.startValue ?: 100
        val e = frameInfo.endValue ?: s
        val v = s + (e - s) * frameInfo.interpolatedKeyframeProgress
        return (v * k).roundToInt().coerceIn(0, 100)
    }
}

fun LottieAnimationView.applyFxTheme(dark: Boolean, darkColor: Int?, darkOpacityK: Float) {
    val fill = KeyPath("**", "fill_main")
    // 라이트로 돌아오면 다크 콜백을 지워 파일 값으로 되돌림. 뷰를 다시 써도 앞 값이 남지 않음 (docs 1204, 지적 11)
    if (!dark || darkColor == null) addValueCallback(fill, LottieProperty.COLOR, null as LottieValueCallback<Int>?)
    if (!dark || darkOpacityK == 1f) addValueCallback(fill, LottieProperty.OPACITY, null as LottieValueCallback<Int>?)
    if (!dark) return
    darkColor?.let { c -> addValueCallback(fill, LottieProperty.COLOR) { _: LottieFrameInfo<Int> -> c } }
    if (darkOpacityK != 1f) addValueCallback(fill, LottieProperty.OPACITY, ScaledOpacity(darkOpacityK))
}
// 빛 묶음 다크 배율(9장 표): fx_light_burst 1.0(가림 빛이라 줄이지 않음), fx_body_glow 0.79, fx_dress_sweep 1.0(소품 매트 안에만 그림). 1f면 콜백 없음

/** fx_dress_sweep 소품 마스크. setComposition 뒤에 부름
 *  - maintainOriginalImageBounds = true: 비트맵을 "비트맵 px x density"가 아니라 에셋 상자(prop_mask 160 x 160)에 맞춰 그림.
 *    기본값(false)이면 원본 해상도 비트맵은 매트 자리가 어긋나고, 160 x 160으로 줄여 넣으면 3배 밀도 기기에서 소품 테두리 밖으로 빛이 1~2px 번짐
 *  - propBitmap: 소품 경계 상자로 자른 원본 해상도 비트맵. 가로세로 비율은 그대로 두면 160 상자에 맞게 늘어남
 *  - 이 뷰는 소품 경계 상자와 같은 자리, 같은 크기에 놓고 FIT_XY(가로세로 따로 늘림). 한 번에 하나만 재생(같은 컴포지션의 에셋을 바꿈) */
fun LottieAnimationView.bindPropMask(propBitmap: android.graphics.Bitmap) {
    maintainOriginalImageBounds = true
    scaleType = android.widget.ImageView.ScaleType.FIT_XY
    updateBitmap("prop_mask", propBitmap)
}

/** 단계 오름 건너뛰기 탭(S0+1200 이후): 따로 도는 fx_body_glow를 f30(최대, 끝 화음 자리)으로 보내고 나머지(f30~f41)를 재생. 이미 f30을 지났으면 그대로 */
fun LottieAnimationView.skipGlowToPeak(peakFrame: Int = 30) {
    if (frame >= peakFrame) return
    frame = peakFrame
    if (!isAnimating) resumeAnimation()
}

/** 흔적 효과(하트, 발자국, 도장) 색은 테마가 아니라 놓이는 바탕으로 고름. 다크 방은 어둡게 누른 베이지라 흰색을 얹으면 안 보임 */
enum class FxSurface { ROOM_FLOOR, ROOM_WALL, STAGE, SHEET }

/** fill_main에 넘길 색(ARGB)과 채우기 불투명도(0~100). 라이트도 파일 값을 그대로 다시 넘겨서 뷰를 다시 써도 앞 값이 남지 않음 */
data class FxTone(val color: Int, val opacity: Int)

object FxTones {
    private const val BLACK = 0xFF000000.toInt()
    private const val WHITE = 0xFFFFFFFF.toInt()
    fun of(fx: String, surface: FxSurface, dark: Boolean): FxTone? = when (fx) {
        // 가장 진할 때 밝기 차: 방 라이트 -10.2, 방 다크 -10.0, 무대 라이트 +9.4(#2458E9), 무대 다크 +14.1(검정)
        "fx_paw_print" -> when (surface) {
            FxSurface.STAGE -> if (dark) FxTone(WHITE, 14) else FxTone(WHITE, 18)
            else -> if (dark) FxTone(BLACK, 16) else FxTone(BLACK, 12)
        }
        "fx_heart_rise" -> if (dark) FxTone(0xFFEC5B81.toInt(), 100) else FxTone(0xFFFF8FA8.toInt(), 100) // 다크 벽보다 L* 10 낮음
        "fx_stamp_paw" -> if (dark) FxTone(0xFFC08A55.toInt(), 100) else FxTone(0xFF8A5A2B.toInt(), 100)
        else -> null // 빛 묶음은 applyFxTheme, 물건 묶음은 applyObjectFxDark(PupFxObject.kt)
    }
}

fun LottieAnimationView.applyFxTone(fx: String, surface: FxSurface, dark: Boolean) {
    val t = FxTones.of(fx, surface, dark) ?: return
    val fill = KeyPath("**", "fill_main")
    addValueCallback(fill, LottieProperty.COLOR) { _: LottieFrameInfo<Int> -> t.color }
    addValueCallback(fill, LottieProperty.OPACITY) { _: LottieFrameInfo<Int> -> t.opacity }
}

/** 발자국 두 개 자리: 스댕이 로티 좌표(1080 칸, 발 기준점 540, 900). 스댕이 로티 상자(left, top, size px)를 넘기면 화면 사각형.
 *  스댕이 로티보다 아래 층에 그림. 둘째는 SECOND_DELAY_MS 뒤. 무대는 스댕이를 크게 그리므로 같은 좌표로 같이 커짐 */
object PawPrintPlace {
    const val BOX = 132f                             // 방 4단계(1080 칸 = 470dp)에서 57dp, 무늬 폭 29dp
    val ROOM = arrayOf(floatArrayOf(500f, 944f), floatArrayOf(580f, 944f))     // walked 마지막 착지 +6, zoom f59: 발 앞 바닥(좌우 40, 아래 44)
    val STAGE = arrayOf(floatArrayOf(500f, 990f), floatArrayOf(580f, 990f))    // bring f58: 내려놓은 선물 상자(아래 끝 945) 앞
    const val SECOND_DELAY_MS = 120L
    fun rect(dogLeft: Float, dogTop: Float, dogSize: Float, c: FloatArray): android.graphics.RectF {
        val k = dogSize / 1080f
        val h = BOX * k / 2f
        val x = dogLeft + c[0] * k
        val y = dogTop + c[1] * k
        return android.graphics.RectF(x - h, y - h, x + h, y + h)
    }
}
