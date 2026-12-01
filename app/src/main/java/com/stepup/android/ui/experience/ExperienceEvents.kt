package com.stepup.android.ui.experience

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import com.stepup.android.domain.RunVerdict
import com.stepup.android.service.WalkSessionService
import com.stepup.android.service.WalkSessionState
import kotlinx.coroutines.channels.BufferOverflow
import kotlinx.coroutines.flow.MutableSharedFlow

/** No replay: a saved operation must never make a sound on a later visit. */
object ExperienceEvents {
    val cues = MutableSharedFlow<FeedbackCue>(extraBufferCapacity = 8, onBufferOverflow = BufferOverflow.DROP_OLDEST)
    fun emit(cue: FeedbackCue) { cues.tryEmit(cue) }
}

fun runFeedbackCue(previous: WalkSessionState, current: WalkSessionState): FeedbackCue? = when {
    current.isActive && !previous.isActive -> FeedbackCue.Start
    current.isActive && current.isPaused != previous.isPaused ->
        if (current.isPaused) FeedbackCue.Pause else FeedbackCue.Resume
    current.lastRewardPoints != null && previous.lastRewardPoints == null ->
        if (current.lastVerdict == RunVerdict.VOID) FeedbackCue.Error else FeedbackCue.Finish
    else -> null
}
// 1km(랩) · 경고는 화면이 꺼져 있어도 울리도록 러닝 서비스가 낸다(com.stepup.android.service.RunSounds) — 여기서는 내지 않는다

/** Compare authoritative service transitions, never the user's intention to start/stop. */
@Composable
fun RunFeedback() {
    val feedback = LocalFeedback.current
    LaunchedEffect(feedback) {
        var previous = WalkSessionService.state.value
        WalkSessionService.state.collect { current ->
            val cue = runFeedbackCue(previous, current)
            previous = current
            if (cue != null) feedback?.play(cue)
        }
    }
}

/** 한 줄 알림(토스트)이 나타날 때 소리 한 번(sfx_ui_toast) — 같은 글이 떠 있는 동안은 다시 울리지 않는다 */
@Composable
fun ToastCue(message: Any?) {
    val feedback = LocalFeedback.current
    LaunchedEffect(message) { if (message != null) feedback?.play(FeedbackCue.Toast) }
}
