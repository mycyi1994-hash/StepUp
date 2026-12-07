package com.stepup.android.ui.experience

import kotlinx.coroutines.channels.BufferOverflow
import kotlinx.coroutines.flow.MutableSharedFlow

/** 화면 밖(뷰모델)에서 낸 소리 · 진동 신호 — 앱 뿌리가 받아 LocalFeedback 으로 낸다(안드로이드 ExperienceEvents 와 같다) */
object ExperienceEvents {
    val cues = MutableSharedFlow<FeedbackCue>(extraBufferCapacity = 8, onBufferOverflow = BufferOverflow.DROP_OLDEST)
    fun emit(cue: FeedbackCue) { cues.tryEmit(cue) }
}

fun runFeedbackCue(
    previous: com.stepup.android.service.WalkSessionState,
    current: com.stepup.android.service.WalkSessionState,
): FeedbackCue? = when {
    current.isActive && !previous.isActive -> FeedbackCue.Start
    current.isActive && current.isPaused != previous.isPaused ->
        if (current.isPaused) FeedbackCue.Pause else FeedbackCue.Resume
    current.lastRewardPoints != null && previous.lastRewardPoints == null ->
        if (current.lastVerdict == RunVerdict.VOID) FeedbackCue.Error else FeedbackCue.Finish
    else -> null
}
// 1km(랩) · 경고는 화면이 꺼져 있어도 울리도록 러닝 서비스가 낸다(com.stepup.android.service.RunSounds) — 여기서는 내지 않는다

/** 러닝 상태가 실제로 바뀐 것을 보고 소리를 낸다(누른 뜻이 아니라 — 안드로이드와 같다) */
@androidx.compose.runtime.Composable
fun RunFeedback() {
    val feedback = LocalFeedback.current
    androidx.compose.runtime.LaunchedEffect(feedback) {
        val run = com.stepup.android.core.AppServices.run.state
        var previous = run.value
        run.collect { current ->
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
