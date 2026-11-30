package com.stepup.android.domain

/**
 * 리뷰 요청 팝업(2026-11-29 사용자 "우리 팝업으로 · 30일마다 · 러닝 0번일 때도"). 우리 디자인 팝업 → Play 스토어 리뷰 화면.
 * 구글 정책을 지킨다 — 보상 없음 · 별 다섯 개를 달라고 하지 않음 · 만족한 사람만 고르지 않음(누구에게나 같은 버튼).
 *
 * 띄우는 곳 둘:
 *  - 러닝 결과: 서버가 적립을 확인한 러닝이고 지금까지 러닝이 [RESULT_MIN_RUNS] 번 이상
 *  - 러닝 홈: 처음 연 날에서 [HOME_MIN_DAYS] 일이 지났고 서로 다른 [HOME_MIN_OPEN_DAYS] 일 넘게 연 사람(러닝 0번도), 러닝 중이 아닐 때
 * 어느 쪽이든 한 번 띄우면 [INTERVAL_DAYS] 일 동안 다시 띄우지 않는다. 날짜는 기기의 날(epoch day).
 */
object ReviewPrompt {
    const val INTERVAL_DAYS = 30L
    const val RESULT_MIN_RUNS = 3
    const val HOME_MIN_DAYS = 7L
    const val HOME_MIN_OPEN_DAYS = 3

    private fun rested(lastShownDay: Long?, today: Long): Boolean = lastShownDay == null || today - lastShownDay >= INTERVAL_DAYS

    fun afterRun(lastShownDay: Long?, today: Long, runs: Int, confirmed: Boolean): Boolean =
        confirmed && runs >= RESULT_MIN_RUNS && rested(lastShownDay, today)

    fun onHome(lastShownDay: Long?, today: Long, firstOpenDay: Long?, openDays: Int, running: Boolean): Boolean =
        !running && firstOpenDay != null && today - firstOpenDay >= HOME_MIN_DAYS && openDays >= HOME_MIN_OPEN_DAYS && rested(lastShownDay, today)
}
