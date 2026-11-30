package com.stepup.android.ui.screens.pup

import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.produceState
import androidx.compose.ui.Modifier
import com.airbnb.lottie.compose.LottieAnimation
import com.airbnb.lottie.compose.LottieCompositionSpec
import com.airbnb.lottie.compose.LottieConstants
import com.airbnb.lottie.compose.animateLottieCompositionAsState
import com.airbnb.lottie.compose.rememberLottieComposition
import com.stepup.ui.res.Res

/** 안드로이드 — main 의 Lottie 그대로. 그림 파일은 Compose 리소스(files/pup)에서 읽는다(앱 assets 는 APK 에 두 벌 넣지 않는다) */
@Composable
actual fun PupDog(level: Int, touching: Boolean, onTouchDone: () -> Unit, modifier: Modifier, stillAt: Float?, fallback: @Composable () -> Unit) {
    val idleJson by produceState<String?>(null, level) { value = runCatching { Res.readBytes("files/pup/lv$level/idle_loop.json").decodeToString() }.getOrNull() }
    val touchJson by produceState<String?>(null, level) { value = runCatching { Res.readBytes("files/pup/lv$level/touch.json").decodeToString() }.getOrNull() }
    val idleSpec = idleJson
    if (idleSpec == null) {
        fallback()
        return
    }
    val idle by rememberLottieComposition(LottieCompositionSpec.JsonString(idleSpec))
    if (stillAt != null) {
        val still = idle
        if (still == null) fallback() else LottieAnimation(still, progress = { stillAt }, modifier = modifier)
        return
    }
    val touch by rememberLottieComposition(LottieCompositionSpec.JsonString(touchJson ?: idleSpec))
    val progress by animateLottieCompositionAsState(
        if (touching) touch else idle,
        iterations = if (touching) 1 else LottieConstants.IterateForever,
        restartOnPlay = true,
    )
    if (touching && progress >= 1f) onTouchDone()
    LottieAnimation(composition = if (touching) touch else idle, progress = { progress }, modifier = modifier)
}
