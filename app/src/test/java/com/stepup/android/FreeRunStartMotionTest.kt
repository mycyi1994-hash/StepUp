package com.stepup.android

import com.stepup.android.ui.screens.walk.FreeRunStartMotion
import com.stepup.android.ui.screens.walk.FreeRunStartMotion.Layer
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * 자유러닝 시작 시퀀스의 시간표(2026-10-17 전달본 motion-spec.json) — 3·2·1·0 → StepUP! → 지도 펼침.
 * 화면은 이 값을 그리기만 한다. 끊김(둘 다 안 보이는 프레임)이 없는지, 스댕이 · 풍선 · 꽃가루가 시간표 안에 있는지 수로 본다.
 */
class FreeRunStartMotionTest {

    private val m = FreeRunStartMotion

    @Test fun `numbers run 3 2 1 0 a second apart and 0 holds 180ms before StepUP`() {
        assertEquals(3, m.digitAt(0))
        assertEquals(3, m.digitAt(999))
        assertEquals(2, m.digitAt(1_000))
        assertEquals(1, m.digitAt(2_000))
        assertEquals(0, m.digitAt(3_000))
        assertEquals(0, m.digitAt(3_179))
        assertEquals(3_180L, m.LAUNCH_AT)
        assertEquals(3_000L, m.digitOnset(3_100))
        // 정상 타임라인 — 펼침 3,760 · 러닝 화면 전체 4,410
        assertEquals(3_760L, m.REVEAL_AT)
        assertEquals(4_410L, m.REVEAL_AT + m.REVEAL_MS)
    }

    @Test fun `recording starts at the tap and the show starts from 3`() {
        // 2026-12-01 — 기록은 "출발"을 누른 순간(t = 0), 연출은 그 위에 3 부터 다 보인다(예전 2026-11-26 판은 StepUP! 부터)
        assertEquals(0L, m.RECORD_AT)
        assertEquals(3, m.digitAt(m.RECORD_AT))
        assertTrue("기록이 펼침보다 먼저", m.RECORD_AT < m.REVEAL_AT)
    }

    @Test fun `coming back mid countdown skips the numbers but never goes back in time`() {
        assertEquals(m.LAUNCH_AT, m.afterAway(0))
        assertEquals(m.LAUNCH_AT, m.afterAway(1_500))
        assertEquals(3_500L, m.afterAway(3_500))
        assertEquals(m.REVEAL_AT + 100, m.afterAway(m.REVEAL_AT + 100))
    }

    @Test fun `each number pops a new balloon that settles, bobs, and stays still with reduced motion`() {
        for (onset in listOf(0L, 1_000L, 2_000L, 3_000L)) {
            val start = m.balloon(onset, reduced = false)
            assertEquals(0.4f, start.alpha, 0.001f)
            assertEquals(0.55f, start.scale, 0.001f)
            // 살짝 넘쳤다가(1.08) 제 크기
            val peak = (0..m.BALLOON_ENTER_MS.toInt()).maxOf { m.balloon(onset + it, reduced = false).scale }
            assertEquals(1.08f, peak, 0.01f)
            assertEquals(1f, m.balloon(onset + m.BALLOON_ENTER_MS, reduced = false).scale, 0f)
            assertEquals(1f, m.balloon(onset + m.BALLOON_ENTER_MS, reduced = false).alpha, 0f)
        }
        // 둥실 — 위아래 폭 · 기울기 안에서 흔들린다
        val bob = (0L..m.BALLOON_BOB_MS step 10).map { m.balloon(500 + it % 400, reduced = false) }
        assertTrue(bob.all { kotlin.math.abs(it.dy) <= m.BALLOON_BOB_DP + 0.001f && kotlin.math.abs(it.tilt) <= m.BALLOON_SWAY_DEG + 0.001f })
        assertTrue(bob.any { it.dy != 0f })
        for (t in listOf(0L, 400L, 1_210L, 3_050L)) assertEquals(FreeRunStartMotion.Look.Shown, m.balloon(t, reduced = true))
    }

    @Test fun `count exit and StepUP enter share one start so no frame shows neither`() {
        for (t in 0L..m.LAUNCH_MS) {
            val count = m.countExit(t, reduced = false).alpha
            val logo = m.wordmarkEnter(t, reduced = false).alpha
            assertTrue("t=$t count=$count logo=$logo — 둘 다 보이지 않는 프레임", count + logo >= 0.99f)
        }
        for (t in 0L..m.REDUCED_FADE_MS) {
            val count = m.countExit(t, reduced = true).alpha
            val logo = m.wordmarkEnter(t, reduced = true).alpha
            assertEquals("모션 감소의 교차 페이드는 같은 시작점에서 200ms", 1f, count + logo, 0.001f)
        }
        // 들어오기 전에는 숫자만, 끝나면 로고만
        assertEquals(1f, m.countExit(-1, reduced = false).alpha, 0f)
        assertEquals(0f, m.wordmarkEnter(-1, reduced = false).alpha, 0f)
        assertEquals(0f, m.countExit(300, reduced = false).alpha, 0.001f)
        // 풍선은 부풀며 터진다
        val exit = m.countExit(300, reduced = false)
        assertEquals(1.3f, exit.scale, 0.001f)
    }

    @Test fun `StepUP overshoots to the right then settles`() {
        val first = m.wordmarkEnter(0, reduced = false)
        assertEquals(-18f, first.dx, 0.001f)
        assertEquals(0.96f, first.scale, 0.001f)
        // 곡선을 지난 진행 72% 지점 — 오른쪽 3 · 1.025
        val peak = (0..300).map { m.wordmarkEnter(it.toLong(), reduced = false) }.maxBy { it.dx }
        assertEquals(3f, peak.dx, 0.3f)
        assertEquals(1.025f, peak.scale, 0.002f)
        assertEquals(FreeRunStartMotion.Look.Shown, m.wordmarkEnter(300, reduced = false))
        // 모션 감소 — 움직이지 않는다
        val reduced = m.wordmarkEnter(100, reduced = true)
        assertEquals(0f, reduced.dx, 0f)
        assertEquals(1f, reduced.scale, 0f)
    }

    @Test fun `StepUP stays 120ms into the reveal then fades over 300ms`() {
        assertEquals(1f, m.wordmarkExit(0, reduced = false).alpha, 0f)
        assertEquals(1f, m.wordmarkExit(120, reduced = false).alpha, 0f)
        assertTrue(m.wordmarkExit(200, reduced = false).alpha < 1f)
        val gone = m.wordmarkExit(420, reduced = false)
        assertEquals(0f, gone.alpha, 0.001f)
        assertEquals(1.045f, gone.scale, 0.001f)
        // 모션 감소 — 바로 200ms 페이드
        assertEquals(0.5f, m.wordmarkExit(100, reduced = true).alpha, 0.001f)
    }

    @Test fun `reveal layers grow from one start, lead first, screen last, all full by 650ms`() {
        for (t in 0L..m.REVEAL_MS) {
            val lead = m.revealFraction(Layer.LEAD, t)
            val accent = m.revealFraction(Layer.ACCENT, t)
            val screen = m.revealFraction(Layer.SCREEN, t)
            assertTrue("t=$t", lead >= accent && accent >= screen)
        }
        assertEquals(0f, m.revealFraction(Layer.SCREEN, 70), 0f)
        assertEquals(1f, m.revealFraction(Layer.LEAD, 500), 0.001f)
        assertEquals(1f, m.revealFraction(Layer.ACCENT, 575), 0.001f)
        assertEquals(1f, m.revealFraction(Layer.SCREEN, 650), 0.001f)
        assertEquals(650L, m.revealDuration(reduced = false))
        assertEquals(200L, m.revealDuration(reduced = true))
    }

    @Test fun `the map wipe starts above the screen and ends below every corner`() {
        val w = 1080f
        val h = 2400f
        val extra = 36f
        for (x in listOf(0f, w / 2, w)) {
            assertTrue("x=$x 시작엔 아무것도 덮지 않는다", m.wipeEdge(0f, x, w, h, extra) <= 0f)
            assertTrue("x=$x 끝엔 아래 끝까지", m.wipeEdge(1f, x, w, h, extra) >= h + extra / 2)
        }
        // 비스듬히 — 왼쪽이 더 내려와 있다
        assertTrue(m.wipeEdge(0.5f, 0f, w, h, extra) > m.wipeEdge(0.5f, w, w, h, extra))
    }

    @Test fun `스댕이는 숫자마다 살짝 콩 뛰고 내려앉아 제 모양으로`() {
        for (onset in listOf(0L, 1_000L, 2_000L)) {
            assertEquals(0f, m.pup(onset, null, reduced = false).hop, 0.001f)
            val top = m.pup(onset + m.PUP_AIR_MS / 2, null, reduced = false)
            assertEquals("가장 높이", m.PUP_HOP, top.hop, 0.001f)
            assertFalse("숫자 동안은 가만히(숨쉬기) 동작", top.happy)
            val land = m.pup(onset + m.PUP_AIR_MS + m.PUP_LAND_MS / 2, null, reduced = false)
            assertTrue(land.scaleX > 1f && land.scaleY < 1f)
            val rest = m.pup(onset + 900, null, reduced = false)
            assertEquals(0f, rest.hop, 0f)
            assertEquals(1f, rest.scaleX, 0f)
            assertEquals(1f, rest.scaleY, 0f)
        }
        // 숨쉬기 동작은 시각을 따라 흐른다
        assertTrue(m.pup(1_600, null, reduced = false).frame > m.pup(600, null, reduced = false).frame)
        // 0 에서는 웅크린다
        assertTrue(m.pup(m.LAUNCH_AT - 1, null, reduced = false).scaleY < 0.9f)
    }

    @Test fun `StepUP 와 함께 신나서 높이 폴짝, 펼침 전에 내려앉고 펼침에서 달려 나간다`() {
        val takeoff = m.pup(m.LAUNCH_AT, null, reduced = false)
        assertTrue(takeoff.happy)
        assertTrue("처음부터 웃는 프레임", takeoff.frame >= m.PUP_TOUCH_FROM)
        assertEquals(m.PUP_JUMP, m.pup(m.LAUNCH_AT + m.PUP_JUMP_MS / 2, null, reduced = false).hop, 0.001f)
        assertTrue(m.PUP_JUMP > m.PUP_HOP)
        // 내려앉음까지 펼침 시각 안에 끝난다 — 시간표는 그대로(펼침 3,760)
        assertTrue(m.LAUNCH_AT + m.PUP_JUMP_MS + m.PUP_LAND_MS <= m.REVEAL_AT)
        val landed = m.pup(m.REVEAL_AT - 1, null, reduced = false)
        assertEquals(0f, landed.hop, 0f)
        assertEquals(1f, landed.scaleY, 0.001f)
        // 펼침 — 웅크렸다가 다 달려 나가고 사라진다. 러닝 화면 층(650ms)보다 먼저
        assertEquals(0f, m.pup(m.REVEAL_AT, 0, reduced = false).dash, 0f)
        val gone = m.pup(m.REVEAL_AT + 480, 480, reduced = false)
        assertEquals(1f, gone.dash, 0.001f)
        assertEquals(0f, gone.alpha, 0.001f)
        assertTrue(m.PUP_DASH_CROUCH_MS + m.PUP_DASH_MS < m.REVEAL_MS)
    }

    @Test fun `모션 감소면 스댕이는 멈춘 그림, 꽃가루도 없다`() {
        for (t in listOf(0L, 200L, 1_210L, 3_100L, 3_300L, 3_700L)) {
            val look = m.pup(t, null, reduced = true)
            assertEquals(0f, look.hop, 0f)
            assertEquals(1f, look.scaleX, 0f)
            assertEquals(1f, look.scaleY, 0f)
            assertEquals(0f, look.tilt, 0f)
            assertEquals(if (t >= m.LAUNCH_AT) m.PUP_TOUCH_STILL else m.PUP_IDLE_STILL, look.frame, 0f)
            assertEquals(t >= m.LAUNCH_AT, look.happy)
            assertEquals(null, m.confetti(t, reduced = true))
        }
        assertEquals(0f, m.pup(m.REVEAL_AT, 100, reduced = true).dash, 0f)
    }

    @Test fun `꽃가루는 풍선이 터진 때부터 잠깐`() {
        assertEquals(null, m.confetti(m.LAUNCH_AT - 1, reduced = false))
        assertEquals(0f, m.confetti(m.LAUNCH_AT, reduced = false)!!, 0f)
        assertEquals(0.5f, m.confetti(m.LAUNCH_AT + m.CONFETTI_MS / 2, reduced = false)!!, 0.001f)
        assertEquals(null, m.confetti(m.LAUNCH_AT + m.CONFETTI_MS, reduced = false))
    }
}
