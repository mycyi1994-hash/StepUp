package com.stepup.android

import com.stepup.android.data.remote.LiteApi
import com.stepup.android.data.remote.LiteCall
import com.stepup.android.data.remote.ServerResult
import com.stepup.android.data.repo.LiteRepository
import com.stepup.android.domain.TrackPoint
import com.stepup.android.domain.lite.Edition
import com.stepup.android.domain.lite.LiteFormat
import com.stepup.android.domain.lite.LiteMe
import com.stepup.android.domain.lite.LiteMonth
import com.stepup.android.domain.lite.LiteRoute
import com.stepup.android.domain.lite.LiteRun
import com.stepup.android.domain.lite.LiteShoe
import com.stepup.android.domain.lite.LiteSplits
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.Json
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.ZoneId

/** LITE 셸(2026-12-01) — 판 고르기 · 서버 대답 읽기(lite_me · lite_runs · lite_run) · 기록 화면 셈 · 사본 */
class LiteShellTest {

    @Test
    fun `판은 LITE 를 쓸 수 있는 빌드에서 LITE 를 적었을 때만 LITE`() {
        assertEquals(Edition.PRO, Edition.of(null, available = true))
        assertEquals(Edition.PRO, Edition.of("", available = true))
        assertEquals(Edition.PRO, Edition.of("lite", available = true))
        assertEquals(Edition.LITE, Edition.of("LITE", available = true))
        // 스토어 판 — 적힌 값과 상관없이 PRO
        assertEquals(Edition.PRO, Edition.of("LITE", available = false))
    }

    @Test
    fun `lite_me 를 읽는다 — 신발 레벨 막대와 남은 걸음`() {
        val me = LiteMe.parse(
            """{"joined":true,"points":1240,"total_m":42300.5,"runs":18,"today_points":12,"today_cap":65,
               "shoe":{"id":"7b6f0f4e-0c1a-4a7e-9a35-3f1d2c4b5a69","model":"BASIC","level":2,"max_level":20,
                       "steps_in_level":5000,"steps_per_level":20000,"cap":65}}""",
        )!!
        assertTrue(me.joined)
        assertEquals(1240L, me.points)
        assertEquals(42.3005, me.totalKm, 1e-9)
        assertEquals(18, me.runs)
        assertEquals(12, me.todayPoints)
        assertEquals(65, me.todayCap)
        val shoe = me.shoe!!
        assertEquals(2, shoe.level)
        assertEquals(15_000L, shoe.toNext)
        assertEquals(0.25f, shoe.progress, 1e-6f)
        assertFalse(shoe.maxed)
    }

    @Test
    fun `아직 라이트 계정이 없거나 배열로 와도 읽고 못 읽으면 null`() {
        assertEquals(LiteMe(joined = false), LiteMe.parse("""{"joined":false,"points":0,"shoe":null}"""))
        assertEquals(300L, LiteMe.parse("""[{"joined":true,"points":"300"}]""")?.points)
        assertNull(LiteMe.parse("not json"))
        assertNull(LiteMe.parse("3"))
    }

    @Test
    fun `끝 레벨 신발은 남은 걸음 0 · 막대 가득`() {
        val top = LiteShoe("s", "BASIC", level = 20, maxLevel = 20, stepsInLevel = 0, stepsPerLevel = 20_000, cap = 160)
        assertTrue(top.maxed)
        assertEquals(0L, top.toNext)
        assertEquals(1f, top.progress, 0f)
    }

    @Test
    fun `lite_runs 를 읽는다 — 시각 · 번개 · 포인트가 쌓이지 않은 러닝`() {
        val runs = LiteRun.parseList(
            """[{"id":"a1b2c3d4-0000-4000-8000-000000000001","started_at":"2026-11-30T07:12:00+09:00","ended_at":"2026-11-30T07:44:14+09:00",
                 "active_sec":1934,"steps":5840,"distance_m":5203.4,"points":120,"flash":false,"verdict":"OK"},
                {"id":"a1b2c3d4-0000-4000-8000-000000000002","started_at":"2026-11-29 10:30:00+00","active_sec":1841,
                 "steps":5000,"distance_m":5000,"points":0,"flash":true,"verdict":"VOID"},
                {"started_at":"broken"}]""",
        )!!
        assertEquals(2, runs.size)
        assertEquals(java.time.OffsetDateTime.parse("2026-11-30T07:12:00+09:00").toInstant().toEpochMilli(), runs[0].startedAt)
        assertEquals(5.2034, runs[0].km, 1e-9)
        assertEquals(372L, runs[0].paceSecPerKm)
        assertFalse(runs[0].void)
        assertTrue(runs[1].flash)
        assertTrue(runs[1].void)
        assertNull(LiteRun.parseList("{oops"))
    }

    @Test
    fun `lite_run 은 경로 · 까닭까지`() {
        val run = LiteRun.parseOne(
            """{"id":"a1b2c3d4-0000-4000-8000-000000000003","started_at":"2026-11-30T07:12:00Z","active_sec":60,"steps":100,
                "distance_m":120,"points":0,"flash":false,"verdict":"VOID","reason":"  너무 빨라서 기록만 남겼어요 ",
                "route":"37.5,127.0,1000;37.501,127.0,2000"}""",
        )!!
        assertEquals("너무 빨라서 기록만 남겼어요", run.reason)
        assertEquals(2, run.route.size)
        assertEquals(TrackPoint(37.501, 127.0, 2000), run.route[1])
    }

    @Test
    fun `서버 0135 모양 — 정수 거리 · 빈 경로 · 번개 글 번호`() {
        val me = LiteMe.parse("""{"joined":true,"points":0,"total_m":5200,"runs":1,"today_points":0,"today_cap":60,
            "shoe":{"id":"x","model":"BASIC","level":20,"max_level":20,"steps_in_level":0,"steps_per_level":20000,"cap":160}}""")!!
        assertEquals(5.2, me.totalKm, 1e-9)
        assertTrue(me.shoe!!.maxed)
        val run = LiteRun.parseOne(
            """{"id":"a1b2c3d4-0000-4000-8000-000000000009","started_at":"2026-12-01T00:00:00+00:00","ended_at":"2026-12-01T00:10:00+00:00",
                "active_sec":600,"steps":1500,"distance_m":1600,"points":50,"flash":true,"flash_post_id":12,"verdict":"OK",
                "route":"","reason":null,"level_before":1,"level_after":1}""",
        )!!
        assertTrue(run.flash)
        assertTrue(run.route.isEmpty())
        assertNull(run.reason)
        assertEquals(1600.0, run.distanceMeters, 0.0)
    }

    @Test
    fun `경로는 글자 · 배열 · 점 객체 · 글자 속 json 모두 읽고 잘못된 점은 버린다`() {
        assertEquals(2, LiteRoute.parse(JsonPrimitive("37.5,127.0;37.6,127.1")).size)
        assertEquals(0L, LiteRoute.parse(JsonPrimitive("37.5,127.0;37.6,127.1"))[0].at)
        val arr = Json.parseToJsonElement("""[[37.5,127.0,1000],[37.6,127.1],[0,0],[999,1]]""")
        assertEquals(listOf(TrackPoint(37.5, 127.0, 1000), TrackPoint(37.6, 127.1, 0)), LiteRoute.parse(arr))
        val objs = Json.parseToJsonElement("""[{"lat":37.5,"lng":127.0,"t":5},{"lat":37.6,"lon":127.1,"at":"2026-11-30T00:00:00Z"}]""")
        val points = LiteRoute.parse(objs)
        assertEquals(5L, points[0].at)
        assertEquals(java.time.Instant.parse("2026-11-30T00:00:00Z").toEpochMilli(), points[1].at)
        assertEquals(1, LiteRoute.parse(JsonPrimitive("""[[37.5,127.0]]""")).size)
        assertTrue(LiteRoute.parse(null).isEmpty())
    }

    @Test
    fun `km 구간은 경계 시각을 두 점 사이에서 나눠 센다`() {
        // 위도 0.001도 ≈ 111.2m — 북쪽으로 곧게, 1m 에 0.36초(6′00″/km)
        val metersPerStep = 111.19492664455873
        val points = (0..30).map { i -> TrackPoint(37.0 + i * 0.001, 127.0, (i * metersPerStep * 360).toLong()) }
        val splits = LiteSplits.of(points)
        assertEquals(3, splits.size)
        splits.forEach { assertEquals(360.0, it.toDouble(), 1.5) }
        // 시각 없는 경로는 구간을 세지 않는다
        assertTrue(LiteSplits.of(points.map { it.copy(at = 0) }).isEmpty())
    }

    @Test
    fun `달력은 그 달에 쌓인 러닝만 센다`() {
        val zone = ZoneId.of("Asia/Seoul")
        fun at(day: Int) = java.time.LocalDate.of(2026, 11, day).atTime(7, 0).atZone(zone).toInstant().toEpochMilli()
        fun run(id: String, day: Int, m: Double, verdict: String = "OK") =
            LiteRun(id, at(day), at(day) + 1, 600, 1000, m, 10, false, verdict)
        val month = LiteMonth.of(
            listOf(run("a", 2, 3000.0), run("b", 2, 2000.0), run("c", 4, 1000.0, "VOID"),
                LiteRun("d", java.time.LocalDate.of(2026, 10, 31).atTime(7, 0).atZone(zone).toInstant().toEpochMilli(), 0, 1, 1, 9000.0, 0, false, "OK")),
            2026, 11, zone,
        )
        assertEquals(setOf(2), month.days)
        assertEquals(5000.0, month.meters, 0.0)
        assertEquals(2, month.runs)
    }

    @Test
    fun `숫자 모양`() {
        assertEquals("32:14", LiteFormat.duration(1934))
        assertEquals("1:02:05", LiteFormat.duration(3725))
        assertEquals("6′12″", LiteFormat.pace(372))
        assertEquals("5.20", LiteFormat.km2(5.2099))
        assertEquals("42.3", LiteFormat.km1(42.39))
        assertEquals("1,240", LiteFormat.count(1240))
    }

    @Test
    fun `서버에 라이트 함수가 없으면 Missing — 숨긴다`() {
        val parse: (String) -> LiteMe? = LiteMe::parse
        assertEquals(LiteCall.Missing, LiteApi.callOf(ServerResult.Rejected("Could not find the function public.lite_me"), parse))
        assertEquals(LiteCall.Missing, LiteApi.callOf(ServerResult.Rejected("PGRST202"), parse))
        assertEquals(LiteCall.Missing, LiteApi.callOf(ServerResult.Rejected("요청이 거절되었습니다 (404)"), parse))
        assertEquals(LiteCall.Missing, LiteApi.callOf(ServerResult.Rejected("lite_disabled"), parse))
        assertEquals(LiteCall.Failed, LiteApi.callOf(ServerResult.Rejected("run_not_found"), parse))
        assertEquals(LiteCall.Failed, LiteApi.callOf(ServerResult.Rejected("permission denied"), parse))
        assertEquals(LiteCall.Failed, LiteApi.callOf(ServerResult.Retry("offline"), parse))
        assertEquals(LiteCall.SignIn, LiteApi.callOf(ServerResult.SignInRequired("x"), parse))
        assertEquals(LiteCall.Failed, LiteApi.callOf(ServerResult.Ok("garbage"), parse))
        assertTrue(LiteApi.callOf(ServerResult.Ok("""{"joined":true,"points":3}"""), parse) is LiteCall.Ok)
    }

    @Test
    fun `러닝 목록 요청 몸통 · 러닝 번호 모양`() {
        assertEquals("""{"p_limit":30}""", LiteApi.runsBody(30, null))
        assertEquals("""{"p_limit":100,"p_before":"1970-01-01T00:00:01Z"}""", LiteApi.runsBody(500, 1000))
        assertTrue(LiteApi.isRunId("a1b2c3d4-0000-4000-8000-000000000001"))
        assertTrue(LiteApi.isRunId("12345"))
        assertFalse(LiteApi.isRunId("1; drop table"))
        assertFalse(LiteApi.isRunId(""))
    }

    @Test
    fun `라이트 가입은 계정마다 한 번 · 다른 계정이면 다시`() = runBlocking {
        var joins = 0
        var mes = 0
        var who = "account:u1"
        val repo = LiteRepository(
            join = { joins++; LiteCall.Ok(LiteMe(joined = true, points = 1)) },
            fetchMe = { mes++; LiteCall.Ok(LiteMe(joined = true, points = 2)) },
            fetchRuns = { _, _ -> LiteCall.Ok(emptyList()) },
            fetchRun = { LiteCall.Failed },
            owner = { who },
        )
        assertEquals(1L, repo.ensureJoined()?.points)
        repo.ensureJoined()
        assertEquals(1, joins)
        assertEquals(2L, repo.refresh()?.points)
        assertEquals(1, mes)
        who = "account:u2"
        repo.forgetAccount()
        assertNull(repo.me.value)
        // 새 계정은 lite_me 보다 lite_join 이 먼저
        assertEquals(1L, repo.refresh()?.points)
        assertEquals(2, joins)
        assertEquals(1, mes)
    }

    @Test
    fun `로그인 전이면 묻지 않고 함수가 없으면 더 묻지 않는다`() = runBlocking {
        var calls = 0
        var who = "guest"
        val repo = LiteRepository(
            join = { calls++; LiteCall.Missing },
            fetchMe = { calls++; LiteCall.Missing },
            fetchRuns = { _, _ -> calls++; LiteCall.Missing },
            fetchRun = { calls++; LiteCall.Missing },
            owner = { who },
        )
        assertNull(repo.ensureJoined())
        assertEquals(0, calls)
        assertEquals(LiteCall.SignIn, repo.runs())
        who = "account:u1"
        assertNull(repo.ensureJoined())
        assertTrue(repo.missing.value)
        assertNull(repo.refresh())
        assertEquals(LiteCall.Missing, repo.runs())
        assertEquals(1, calls)
    }
}
