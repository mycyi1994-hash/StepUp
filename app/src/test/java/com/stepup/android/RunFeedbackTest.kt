package com.stepup.android

import com.stepup.android.domain.RunVerdict
import com.stepup.android.service.RunLap
import com.stepup.android.service.WalkSessionState
import com.stepup.android.ui.experience.FeedbackCue
import com.stepup.android.ui.experience.runFeedbackCue
import com.stepup.android.service.RunSound
import com.stepup.android.service.RunSounds
import com.stepup.android.domain.RunOverspeed
import org.junit.Assert.*
import org.junit.Test

class RunFeedbackTest {
    private val idle = WalkSessionState()
    private val running = idle.copy(isActive = true, startedAt = 123L)

    @Test fun timeAndStepUpdatesStayQuiet() {
        assertNull(runFeedbackCue(running, running.copy(steps = 200, elapsedSec = 60)))
    }
    @Test fun committedStartPauseAndResumeHaveDistinctCues() {
        val paused = running.copy(isPaused = true)
        assertEquals(FeedbackCue.Start, runFeedbackCue(idle, running))
        assertEquals(FeedbackCue.Pause, runFeedbackCue(running, paused))
        assertEquals(FeedbackCue.Resume, runFeedbackCue(paused, running))
    }
    @Test fun invalidSettlementNeverCelebratesAndExistingReceiptNeverReplays() {
        val receipt = idle.copy(lastRewardPoints = 15.0)
        assertEquals(FeedbackCue.Finish, runFeedbackCue(running, receipt))
        assertNull(runFeedbackCue(receipt, receipt))
        assertEquals(FeedbackCue.Error, runFeedbackCue(running, receipt.copy(lastVerdict = RunVerdict.VOID)))
    }
    @Test fun lapIsLeftToTheRunServiceSoItNeverRingsTwice() {
        val lap = running.copy(laps = listOf(RunLap(1, 1.0, 360)))
        assertNull(runFeedbackCue(running, lap))
        assertNull(runFeedbackCue(lap, idle))
    }

    // 1km · 경고는 러닝 서비스가 낸다(화면이 꺼져 있어도) — 한 번씩만, 러닝이 아니면 내지 않는다
    @Test fun runServiceRingsLapAndWarningsOnceEach() {
        val lap = running.copy(laps = listOf(RunLap(1, 1.0, 360)))
        assertEquals(RunSound.LAP, RunSounds.cueOf(running, lap, wornAlerted = false))
        assertNull(RunSounds.cueOf(lap, lap.copy(elapsedSec = 361), wornAlerted = false))
        assertNull(RunSounds.cueOf(lap, idle, wornAlerted = false))
        assertNull(RunSounds.cueOf(idle, lap, wornAlerted = false))
        val still = running.copy(still = true)
        assertEquals(RunSound.WARNING, RunSounds.cueOf(running, still, wornAlerted = false))
        assertNull(RunSounds.cueOf(still, still.copy(elapsedSec = 90), wornAlerted = false))
        val fast = running.copy(overspeed = RunOverspeed.Streak(since = 1_000L, lastAt = 1_000L))
        assertEquals(RunSound.WARNING, RunSounds.cueOf(running, fast, wornAlerted = false))
        assertNull(RunSounds.cueOf(fast, fast.copy(overspeed = RunOverspeed.Streak(1_000L, 5_000L)), wornAlerted = false))
    }
}
