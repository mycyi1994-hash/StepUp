package com.stepup.android.ui.screens.pup.sound

// 장 번호 대응(기획서 31.19 머리와 같음): 주석의 원본 5장 = 기획서 31.5, 9장 = 31.9, 13장 = 31.19, 2.x = 31.2.x, 16장 R1 = 29장 S8, 16장 W1 = 29장 S10, spec_patch = 기획서 9장과 23장
// 효과 로티 물건 묶음(fx_kibble_pour, fx_ball_hop, fx_gift_drop) 색과 단계 그림
// out/av/lottie_fx/_tools/fx_G2_object.py가 만듦. 값은 live_slots.json(방 그림자, dark_mid)과 placed/lv{k}/bowl_5.png 사료 색에서 뽑음
// 파일은 라이트 값 하나(4단계 그림, 4단계 사료 색). 다크와 다른 단계는 KeyPath로 바꿈. applyFxTheme(fill_main만)은 이 묶음에 쓰지 않음
// 반올림 규칙 하나: 8비트 = (c x mul + add).roundToInt(). 검수용 다크 굽기 판(fx/qa/*_dark.json)과 같은 값

import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.ColorFilter
import android.graphics.ColorMatrixColorFilter
import com.airbnb.lottie.LottieAnimationView
import com.airbnb.lottie.LottieProperty
import com.airbnb.lottie.model.KeyPath
import com.airbnb.lottie.value.LottieFrameInfo
import com.airbnb.lottie.value.LottieValueCallback
import kotlin.math.roundToInt

object PupObjectFx {
    /** 방 어둡게 값(live_slots.json rooms.<k>.dark_mid). 방 물건 그림, 그림자 색에 같이 씀 */
    val DARK_MID: Map<Int, Pair<Float, Float>> = mapOf(
        1 to (0.689f to 2.3f), 2 to (0.691f to 1.9f), 3 to (0.696f to 0.7f), 4 to (0.693f to 1.7f), 5 to (0.692f to 1.2f), 6 to (0.688f to 2.4f), 7 to (0.692f to 2.2f),
    )
    /** 방 접지 그림자 색(live_slots.json shadow.color = 70, 45, 30). 진하기는 파일 값(바깥 22%, 공 핵 30%) 그대로 */
    const val SHADOW_RGB = 0x462D1E
    /** 그림자 그라데이션 11칸(가운데 -> 끝, 0.1 간격) 진하기 (1 - r^2)^1.6. 파일의 칸 수와 같아야 함 */
    val SHADOW_STOP_ALPHA = floatArrayOf(1.0f, 0.984f, 0.9368f, 0.8599f, 0.7566f, 0.6311f, 0.4897f, 0.3405f, 0.195f, 0.0701f, 0.0f)
    /** 단계별 사료 라이트 색(placed/lv{k}/bowl_5.png): [알갱이 fill_main, 그늘 fill_shadow]. Lv.1~2는 젖병이라 재생 안 함 */
    val KIBBLE: Map<Int, IntArray> = mapOf(
        3 to intArrayOf(0xF2D69E, 0xB89B6E),
        4 to intArrayOf(0xF2D69A, 0xB69A6B),
        5 to intArrayOf(0xF6D692, 0xBC9C68),
        6 to intArrayOf(0xF6D692, 0xBB9E6C),
        7 to intArrayOf(0xF6D692, 0xBEA370),
    )

    /** rgb x mul + add(방 어둡게 판 flat 식). mul 1, add 0이면 그대로 */
    fun tone(rgb: Int, mul: Float, add: Float): Int {
        fun ch(c: Int) = (c * mul + add).roundToInt().coerceIn(0, 255)
        return Color.rgb(ch(rgb shr 16 and 0xFF), ch(rgb shr 8 and 0xFF), ch(rgb and 0xFF))
    }

    /** 이미지 레이어 이름 = 이미지 asset id */
    fun imageId(fx: String): String? = when (fx) {
        "fx_ball_hop" -> "img_ball"
        "fx_gift_drop" -> "img_gift"
        else -> null
    }

    /** 단계 그림 경로(방 그림과 같은 파일) */
    fun stageArt(fx: String, stage: Int): String? = when (fx) {
        "fx_ball_hop" -> "placed/lv$stage/ball.png"
        "fx_gift_drop" -> "placed/lv$stage/gift.png"
        else -> null
    }
}

/**
 * 물건 효과 로티 색. dark = false면 파일 값(라이트)으로 되돌림. 뷰를 다시 써도 앞 값이 남지 않음
 * fx_kibble_pour: fill_main, fill_shadow 색 = 그 단계 사료 색(다크면 x 그 단계 dark_mid)
 * fx_ball_hop, fx_gift_drop: fill_shadow 그라데이션 색 = 방 그림자 색(다크면 x dark_mid). 진하기는 파일 값 그대로
 *   이미지 레이어 img_ball, img_gift = 다크면 dark_mid COLOR_FILTER(방 물건 그림과 같은 값), 라이트면 필터 없음
 */
fun LottieAnimationView.applyObjectFxDark(fx: String, stage: Int, dark: Boolean) {
    val (m, d) = if (dark) PupObjectFx.DARK_MID.getValue(stage) else (1f to 0f)
    val shadow = KeyPath("**", "fill_shadow")
    if (fx == "fx_kibble_pour") {
        val k = PupObjectFx.KIBBLE.getValue(stage.coerceIn(3, 7))
        val main = PupObjectFx.tone(k[0], m, d)
        val shade = PupObjectFx.tone(k[1], m, d)
        addValueCallback(KeyPath("**", "fill_main"), LottieProperty.COLOR) { _: LottieFrameInfo<Int> -> main }
        addValueCallback(shadow, LottieProperty.COLOR) { _: LottieFrameInfo<Int> -> shade }
        return
    }
    val c = PupObjectFx.tone(PupObjectFx.SHADOW_RGB, m, d)
    val a = PupObjectFx.SHADOW_STOP_ALPHA
    val stops = Array(a.size) { i -> Color.argb((a[i] * 255).roundToInt(), Color.red(c), Color.green(c), Color.blue(c)) }
    addValueCallback(shadow, LottieProperty.GRADIENT_COLOR) { _: LottieFrameInfo<Array<Int>> -> stops }
    val img = KeyPath(PupObjectFx.imageId(fx) ?: return)
    if (dark) {
        val cm = ColorMatrixColorFilter(floatArrayOf(m, 0f, 0f, 0f, d, 0f, m, 0f, 0f, d, 0f, 0f, m, 0f, d, 0f, 0f, 0f, 1f, 0f))
        addValueCallback(img, LottieProperty.COLOR_FILTER) { _: LottieFrameInfo<ColorFilter> -> cm }
    } else {
        addValueCallback(img, LottieProperty.COLOR_FILTER, null as LottieValueCallback<ColorFilter>?)
    }
}

/**
 * 단계 그림 넣기(composition이 붙은 뒤). 파일 그림은 4단계라 다른 단계는 placed/lv{k}/ball.png, gift.png로 바꿈
 * 그림을 파일 이미지 칸 크기(w x h px)로 맞춰 넣음. Lottie는 updateBitmap 그림을 그 그림 px 크기로 그리므로 맞추지 않으면 크기가 달라짐
 * 단계 그림 가로세로 비는 4단계와 1.1% 안으로 같음. 뷰 배율(공 ball.w / 41.8, 상자 gift.w / 51.6)로 방 그림과 같은 폭이 됨
 */
fun LottieAnimationView.setObjectFxStageArt(fx: String, art: Bitmap) {
    val id = PupObjectFx.imageId(fx) ?: return
    val asset = composition?.images?.get(id) ?: return
    val bmp = if (art.width == asset.width && art.height == asset.height) art
    else Bitmap.createScaledBitmap(art, asset.width, asset.height, true)
    updateBitmap(id, bmp)
}
