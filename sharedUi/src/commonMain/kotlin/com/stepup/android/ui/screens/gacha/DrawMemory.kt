package com.stepup.android.ui.screens.gacha

import com.stepup.android.domain.DrawKind

/**
 * 뽑기 화면이 앱을 다시 열어도 기억하는 것 두 가지.
 *
 * - 결과를 아직 모르는 요청([PendingDraw]) — 보내기 전에 적고, 결과를 확인하면 지운다. 뒤로 가거나 앱이 죽어도
 *   다시 열면 "결과 확인"(26)으로 이어서 확인한다. 새 뽑기는 그동안 막는다.
 * - 계정마다 마지막으로 본 "러닝으로 받은 상급 기회" 수와 그 게임 날짜(한국) — 러닝이 반영돼 늘었을 때만 짧게 알린다(18).
 *   서버의 오늘 지급 수는 날마다 0 부터라, 어제 본 수는 오늘 0 으로 본다([seenOn]).
 *
 * 둘 다 서버 값을 **비교하는 기준**일 뿐 수를 만들지 않는다. 기회 · 결과는 언제나 서버에서 다시 읽는다.
 */
interface DrawMemory {
    fun pending(): PendingDraw?
    fun keep(pending: PendingDraw)
    fun forget()
    fun seenRunChances(account: String?): Int?
    fun seeRunChances(account: String?, count: Int)
}

/**
 * 기억한 수를 오늘 기준으로 — 기억이 없으면 null(처음 보는 수는 알리지 않는다), 다른 날 본 수면 0
 * (어제 4 를 보고 오늘 2 를 받으면 2 를 알린다). 날짜 없이 적힌 예전 기억은 그대로 쓴다.
 */
fun seenOn(count: Int?, day: String?, today: kotlinx.datetime.LocalDate): Int? = when {
    count == null -> null
    day == null || day == today.toString() -> count
    else -> 0
}

internal fun gameToday(): kotlinx.datetime.LocalDate =
    kotlinx.datetime.com.stepup.android.domain.todayIn(com.stepup.android.domain.DailyRewards.GAME_ZONE)

/** 기기 검사 · 흉내 낸 서버용 — 프로세스 안에서만 */
class InMemoryDrawMemory : DrawMemory {
    @kotlin.concurrent.Volatile private var pending: PendingDraw? = null
    private val seen = com.stepup.android.domain.ConcurrentMap<String, Int>()

    override fun pending(): PendingDraw? = pending
    override fun keep(pending: PendingDraw) { this.pending = pending }
    override fun forget() { pending = null }
    override fun seenRunChances(account: String?): Int? = seen[account.orEmpty()]
    override fun seeRunChances(account: String?, count: Int) { seen[account.orEmpty()] = count }
}
