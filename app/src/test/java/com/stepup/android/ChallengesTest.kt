package com.stepup.android

import com.stepup.android.data.remote.ChallengeApi
import com.stepup.android.domain.ChallengeKind
import com.stepup.android.domain.ChallengePast
import com.stepup.android.domain.ChallengePreview
import com.stepup.android.domain.ChallengeWeek
import java.time.LocalDate
import java.time.ZonedDateTime
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class ChallengesTest {
    private val body = """
        {"on": true, "week": "2026-12-07", "today": "2026-12-10", "ends_at": "2026-12-13T15:00:00+00:00",
         "runs": [{"id": 3, "km": 2.7, "day": "2026-12-09", "started_at": "2026-12-09T11:40:00+00:00"},
                  {"id": 2, "km": 1.4, "day": "2026-12-08", "started_at": "2026-12-08T12:05:00+00:00"},
                  {"id": 1, "km": 2.1, "day": "2026-12-07", "started_at": "2026-12-06T22:12:00+00:00"}],
         "challenges": [
          {"code": "WEEK_10KM", "kind": "WEEK_KM", "goal": 10, "day_km": 0, "min_km": 0, "night_hour": 20, "joined": true, "claimed": false,
           "progress": 6.2, "current": 0, "days": [], "achieved": false, "people": 2},
          {"code": "STREAK_5", "kind": "STREAK_DAYS", "goal": 5, "day_km": 1, "min_km": 0, "night_hour": 20, "joined": true, "claimed": false,
           "progress": 3, "current": 3, "days": ["2026-12-07", "2026-12-08", "2026-12-09"], "achieved": false, "people": 5},
          {"code": "NIGHT_3", "kind": "NIGHT_RUNS", "goal": 3, "day_km": 0, "min_km": 2, "night_hour": 20, "joined": false, "claimed": false,
           "progress": 1, "current": 0, "days": [], "achieved": false, "people": 864},
          {"code": "ONE_5KM", "kind": "SINGLE_KM", "goal": 5, "day_km": 0, "min_km": 0, "night_hour": 20, "joined": true, "claimed": false,
           "progress": 2.7, "current": 0, "days": [], "achieved": false, "people": 1284},
          {"code": "NEW_KIND", "kind": "SOMETHING", "goal": 1}
         ]}
    """.trimIndent()

    @Test
    fun parsesWeekAndSkipsUnknownKinds() {
        val w = ChallengeWeek.parse(body)!!
        assertTrue(w.on)
        assertEquals(LocalDate.of(2026, 12, 7), w.week)
        assertEquals(4, w.challenges.size)
        assertEquals(3, w.runs.size)
        assertEquals(LocalDate.of(2026, 12, 7), w.runs.last().day)
        assertEquals(4, w.daysLeft())
        assertEquals(2.7, w.bestKm, 1e-9)
        assertEquals(listOf("NIGHT_3"), w.open.map { it.code })
        // 달성에 가까운 차례
        assertEquals(listOf("WEEK_10KM", "STREAK_5", "ONE_5KM"), w.inProgress.map { it.code })
    }

    @Test
    fun offMeansEmpty() {
        val w = ChallengeWeek.parse("""{"on": false}""")!!
        assertFalse(w.on)
        assertTrue(w.challenges.isEmpty())
        assertNull(ChallengeWeek.parse("not json"))
    }

    @Test
    fun previewAddsThisRun() {
        val w = ChallengeWeek.parse(body)!!
        val start = ZonedDateTime.of(2026, 12, 10, 19, 28, 0, 0, ChallengeWeek.ZONE).toInstant().toEpochMilli()
        val moves = ChallengePreview.moves(w, 4.2, start).associateBy { it.challenge.code }
        assertEquals(10.4, moves.getValue("WEEK_10KM").after, 1e-9)
        assertTrue(moves.getValue("WEEK_10KM").reaches)
        assertEquals(4.0, moves.getValue("STREAK_5").after, 1e-9)
        assertEquals(4.2, moves.getValue("ONE_5KM").after, 1e-9)
        assertFalse(moves.getValue("ONE_5KM").reaches)
        // 참여하지 않은 밤 러닝은 미리보지 않는다
        assertNull(moves["NIGHT_3"])
        assertEquals("WEEK_10KM", ChallengePreview.closest(moves.values.toList())?.challenge?.code)
    }

    @Test
    fun streakNeedsDayKmAndNightNeedsHour() {
        val w = ChallengeWeek.parse(body.replace("\"joined\": false", "\"joined\": true"))!!
        val morning = ZonedDateTime.of(2026, 12, 10, 7, 0, 0, 0, ChallengeWeek.ZONE).toInstant().toEpochMilli()
        val m = ChallengePreview.moves(w, 0.5, morning).associateBy { it.challenge.code }
        assertEquals(3.0, m.getValue("STREAK_5").after, 1e-9)
        assertEquals(1.0, m.getValue("NIGHT_3").after, 1e-9)
        val night = ZonedDateTime.of(2026, 12, 10, 21, 0, 0, 0, ChallengeWeek.ZONE).toInstant().toEpochMilli()
        assertEquals(2.0, ChallengePreview.moves(w, 2.0, night).first { it.challenge.code == "NIGHT_3" }.after, 1e-9)
        // 다른 주의 러닝은 세지 않는다
        val nextWeek = ZonedDateTime.of(2026, 12, 14, 21, 0, 0, 0, ChallengeWeek.ZONE).toInstant().toEpochMilli()
        assertTrue(ChallengePreview.moves(w, 9.0, nextWeek).isEmpty())
    }

    @Test
    fun parsesHistory() {
        val h = ChallengePast.parse(
            """[{"code": "WEEK_10KM", "kind": "WEEK_KM", "goal": 10, "week": "2026-11-30", "progress": 8.4, "achieved": false, "claimed": false}]""",
        )!!
        assertEquals(ChallengeKind.WEEK_KM, h.single().kind)
        assertEquals(8.4, h.single().progress, 1e-9)
    }

    @Test
    fun codeBodyKeepsOnlyCodeLetters() {
        assertEquals("{\"p_code\":\"WEEK_10KM\"}", ChallengeApi.codeBody("WEEK_10KM\"}"))
    }

    @Test
    fun streakWindowStartsAtCurrentRunAndFitsTheWeek() {
        val mon = LocalDate.of(2026, 12, 7)
        fun d(n: Int) = mon.plusDays(n.toLong())
        val ch = com.stepup.android.domain.Challenge("STREAK_5", ChallengeKind.STREAK_DAYS, 5.0, days = listOf(d(0), d(1), d(2)))
        // 시안 07: 월 · 화 · 수 채움, 오늘 목 — 칸은 7 ~ 11일
        assertEquals((0..4).map(::d), ch.streakWindow(mon, d(3)))
        // 이어진 날이 끊겼으면 오늘부터, 주를 넘으면 일요일에 맞춤
        assertEquals((2..6).map(::d), ch.streakWindow(mon, d(5)))
        val none = ch.copy(days = emptyList())
        assertEquals((1..5).map(::d), none.streakWindow(mon, d(1)))
        // 이미 채운 주는 처음 채운 다섯 날
        val done = ch.copy(days = (1..5).map(::d), achieved = true)
        assertEquals((1..5).map(::d), done.streakWindow(mon, d(6)))
    }
}
