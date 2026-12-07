package com.stepup.android.ui.screens.pup

import androidx.compose.foundation.layout.Box
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier

/** iOS — 강아지 애니메이션(Lottie)은 아직 없다. 누를 자리만 둔다 */
@Composable
actual fun PupDog(level: Int, touching: Boolean, onTouchDone: () -> Unit, modifier: Modifier, stillAt: Float?, fallback: @Composable () -> Unit) {
    if (touching) onTouchDone()
    if (stillAt != null) fallback() else Box(modifier)
}
