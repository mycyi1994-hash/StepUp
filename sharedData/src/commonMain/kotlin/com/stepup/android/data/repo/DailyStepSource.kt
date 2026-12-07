package com.stepup.android.data.repo

import kotlinx.coroutines.flow.StateFlow

/**
 * 오늘 걸음을 세는 기기 센서(안드로이드 StepTracker · iOS 걸음 측정) — StepRepository 가 이것만 본다(2026-11-03 iOS C4).
 */
interface DailyStepSource {
    val todaySteps: StateFlow<Int>
    val isAvailable: Boolean
    fun start()
    /** 시험용 걸음(데모 · 기기 검사) */
    fun simulateSteps(count: Int)

    /** 센서가 낸 걸음과 그것을 잰 날 — 화면의 오늘 걸음은 그날 값일 때만 보인다([StepReading.shownOn]) */
    val reading: StateFlow<StepReading>

    /** 그날 걸음이 적어도 [steps] 였다(폰 기록에서 되살림) — 센서가 그보다 낮게 시작하지 않게. 센서가 따로 들고 있지 않으면 할 일이 없다 */
    fun raiseFloor(day: Long, steps: Int) {}
}

/** 걸음 수와 그것을 잰 날(epoch day) */
data class StepReading(val day: Long, val steps: Int) {
    /** [today] 에 보일 오늘 걸음 — 다른 날에 잰 값이면 0(새 날의 첫 센서 값이 오기 전) */
    fun shownOn(today: Long): Int = if (day == today) steps else 0
}
