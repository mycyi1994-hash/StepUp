package com.stepup.android

import com.stepup.android.service.RunGroup
import com.stepup.android.service.RunSaveStatus
import com.stepup.android.service.WalkSessionState
import com.stepup.android.wear.WatchBridge
import com.stepup.watchlink.WatchRun
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class WatchLinkTest {
    @Test
    fun `보낸 그대로 읽는다`() {
        val run = WatchRun(at = 123, active = true, paused = true, elapsedSec = 75, km = "1.23", pace = "5'30\"", runSteps = 900, todaySteps = 4321, group = true)
        assertEquals(run, WatchRun.decode(run.encode()))
    }

    @Test
    fun `모르는 칸은 건너뛰고 빈 값은 null`() {
        val r = WatchRun.decode("v=9\nnew=x\na=1\ne=10".toByteArray())!!
        assertTrue(r.active)
        assertEquals(10, r.elapsedSec)
        assertNull(WatchRun.decode(ByteArray(0)))
        assertNull(WatchRun.decode("a=1".toByteArray()))
    }

    @Test
    fun `달리는 중에만 시간이 흐르고 1분까지만`() {
        val r = WatchRun(at = 1_000, active = true, elapsedSec = 10)
        assertEquals(15, r.elapsedAt(6_000))
        assertEquals(70, r.elapsedAt(1_000 + 10 * 60_000))
        assertEquals(10, r.copy(paused = true).elapsedAt(6_000))
    }

    @Test
    fun `폰 상태를 워치 값으로`() {
        val idle = WatchBridge.snapshot(WalkSessionState(), 500)
        assertFalse(idle.active)
        assertEquals(500, idle.todaySteps)
        val crew = WatchBridge.snapshot(
            WalkSessionState(isActive = true, isPaused = true, elapsedSec = 60, steps = 100, group = RunGroup.CREW, saveStatus = RunSaveStatus.IDLE),
            700,
        )
        assertTrue(crew.active && crew.paused && crew.group)
        assertEquals(100, crew.runSteps)
    }

    @Test
    fun `가민으로 보내는 칸은 갤럭시와 같은 이름`() {
        val m = WatchRun(active = true, elapsedSec = 61, km = "0.40", todaySteps = 10).toMap()
        assertEquals(setOf("v", "a", "p", "s", "e", "km", "pc", "rs", "ts", "g"), m.keys)
        assertEquals(61, m["e"])
        assertEquals(true, m["a"])
    }
}
