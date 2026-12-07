package com.stepup.android.domain

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** 리뷰 요청 팝업 규칙 — 30일에 한 번 · 결과는 적립 확인 + 러닝 3번 · 홈은 7일 · 3일(러닝 0번도) */
class ReviewPromptTest {
    @Test fun `결과 화면 — 적립 확인 · 러닝 3번 이상 · 30일`() {
        assertTrue(ReviewPrompt.afterRun(null, 100, runs = 3, confirmed = true))
        assertFalse(ReviewPrompt.afterRun(null, 100, runs = 2, confirmed = true))
        assertFalse(ReviewPrompt.afterRun(null, 100, runs = 5, confirmed = false))
        assertFalse(ReviewPrompt.afterRun(80, 100, runs = 5, confirmed = true))
        assertTrue(ReviewPrompt.afterRun(70, 100, runs = 5, confirmed = true))
    }

    @Test fun `러닝 홈 — 러닝 0번도 · 7일 · 3일 넘게 · 러닝 중 아님`() {
        assertTrue(ReviewPrompt.onHome(null, 100, firstOpenDay = 93, openDays = 3, running = false))
        assertFalse(ReviewPrompt.onHome(null, 100, firstOpenDay = 95, openDays = 5, running = false))
        assertFalse(ReviewPrompt.onHome(null, 100, firstOpenDay = 80, openDays = 2, running = false))
        assertFalse(ReviewPrompt.onHome(null, 100, firstOpenDay = 80, openDays = 9, running = true))
        assertFalse(ReviewPrompt.onHome(90, 100, firstOpenDay = 10, openDays = 9, running = false))
    }
}
