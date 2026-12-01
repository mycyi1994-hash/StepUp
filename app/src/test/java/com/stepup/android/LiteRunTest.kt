package com.stepup.android

import com.stepup.android.data.local.AppDatabase
import com.stepup.android.data.local.LITE_RUNS
import com.stepup.android.data.local.LiteRunDao
import com.stepup.android.data.local.PRO_RUNS
import com.stepup.android.data.local.UploadState
import com.stepup.android.data.local.WalkSessionEntity
import com.stepup.android.data.remote.LiteRunApi
import com.stepup.android.data.remote.LiteRunRecorded
import com.stepup.android.data.remote.LiteRunRecorder
import com.stepup.android.data.remote.ServerResult
import com.stepup.android.data.repo.LiteRunUploads
import com.stepup.android.domain.LiteRunLocal
import com.stepup.android.domain.LiteRunText
import com.stepup.android.domain.RunEdition
import com.stepup.android.ui.lite.run.LitePoints
import com.stepup.android.ui.lite.run.LiteResultRules
import com.stepup.android.ui.lite.run.LiteStartMotion
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.long
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * 라이트 러닝(2026-12-01) — 폰 DB 판 24 · 프로 / 라이트 기록 가르기 · 올리기 길(lite_record_run) · 3 · 2 · 1 · 결과의 포인트 칩.
 * 라이트 러닝이 프로의 SUP · 신발 · 크루 · 내 기록에 섞이지 않는 것이 이 판의 뼈대라, 가르는 질의를 원본에서 읽어 못 박는다.
 */
class LiteRunTest {

    // ── 폰 DB 판 24 ──────────────────────────────────────────────

    @Test fun `폰 DB 판 24 — 판 · 판 이름 칸(기본 PRO) · 라이트 번개 글 칸(기본 0)을 더하고 마이그레이션 목록에 있다`() {
        val version = Regex("""(?m)^\s*version\s*=\s*(\d+)\s*,?\s*$""").find(source("data/local/AppDatabase.kt"))!!.groupValues[1].toInt()
        assertEquals(24, version)
        assertTrue(AppDatabase.MIGRATION_23_24 in AppDatabase.MIGRATIONS)
        assertEquals(23, AppDatabase.MIGRATION_23_24.startVersion)
        assertEquals(24, AppDatabase.MIGRATION_23_24.endVersion)
        assertEquals((6 until version).toList(), AppDatabase.MIGRATIONS.map { it.startVersion })

        val sql = mutableListOf<String>()
        val db = java.lang.reflect.Proxy.newProxyInstance(
            javaClass.classLoader, arrayOf(androidx.sqlite.db.SupportSQLiteDatabase::class.java),
        ) { _, method, args ->
            if (method.name == "execSQL") sql += args!![0] as String
            null
        } as androidx.sqlite.db.SupportSQLiteDatabase
        AppDatabase.MIGRATION_23_24.migrate(db)
        assertEquals(
            listOf(
                "ALTER TABLE walk_sessions ADD COLUMN edition TEXT NOT NULL DEFAULT 'PRO'",
                "ALTER TABLE walk_sessions ADD COLUMN flashPostId INTEGER NOT NULL DEFAULT 0",
            ),
            sql,
        )
        // 새 줄도 프로가 기본 — 프로 화면 · 올리기가 예전처럼 적은 줄을 그대로 읽는다
        val row = row(edition = null)
        assertEquals("PRO", row.edition)
        assertEquals(0L, row.flashPostId)
        // 만든 판 24 의 표 모양에도 같은 기본값이 적혀 있다(Room 이 마이그레이션 뒤 표를 맞대어 본다)
        val schema = java.io.File(root(), "schemas/com.stepup.android.data.local.AppDatabase/24.json").readText()
        assertTrue("`edition` TEXT NOT NULL DEFAULT 'PRO'" in schema)
        assertTrue("`flashPostId` INTEGER NOT NULL DEFAULT 0" in schema)
    }

    @Test fun `판 이름 — 모르는 이름은 프로(판 24 전의 줄 · 깨진 값)`() {
        assertEquals(RunEdition.LITE, RunEdition.of("LITE"))
        assertEquals(RunEdition.PRO, RunEdition.of("PRO"))
        assertEquals(RunEdition.PRO, RunEdition.of(null))
        assertEquals(RunEdition.PRO, RunEdition.of("lite"))
    }

    // ── 프로 / 라이트 가르기 — 질의 원본 ─────────────────────────────

    @Test fun `프로 질의는 모두 프로 줄만 — 내 기록 · 홈 · 순위 · 코칭 · 올리기가 라이트 러닝을 읽지 않는다`() {
        assertEquals("edition = 'PRO'", PRO_RUNS)
        val queries = daoQueries("WalkSessionDao")
        assertTrue("WalkSessionDao 질의를 읽지 못했다", queries.size >= 30)
        val missing = queries.filterNot { (_, sql) -> "\$PRO_RUNS" in sql }.map { it.first }
        assertEquals("라이트 줄을 가리지 않는 프로 질의", emptyList<String>(), missing)
        // 올리기 대기열(record_session 으로 가는 길)은 특히 — 라이트 러닝이 프로 SUP 로 올라가면 안 된다
        assertTrue(queries.any { it.first == "pendingUploads" && "\$PRO_RUNS" in it.second })
    }

    @Test fun `라이트 질의는 모두 라이트 줄만`() {
        assertEquals("edition = 'LITE'", LITE_RUNS)
        val queries = daoQueries("LiteRunDao", file = "data/local/LiteRunDao.kt")
        assertTrue(queries.size >= 3)
        assertEquals(emptyList<String>(), queries.filterNot { (_, sql) -> "\$LITE_RUNS" in sql }.map { it.first })
    }

    // ── 올리기(lite_record_run) ──────────────────────────────────────

    @Test fun `라이트 러닝은 lite_record_run 으로 — 서버가 정한 포인트 · 판정을 적고 다시 읽을 신호를 낸다`() = runBlocking {
        val dao = FakeLiteDao(listOf(row(id = 1, flashPostId = 77)))
        val recorder = FakeRecorder { ServerResult.Ok(answer(points = 52, levelUp = true, level = 2)) }
        val uploads = LiteRunUploads(dao, recorder, owner = { OWNER }, now = { 9L })
        var signals = 0
        val job = kotlinx.coroutines.CoroutineScope(kotlinx.coroutines.Dispatchers.Unconfined).launchCollect(uploads) { signals++ }

        val run = uploads.uploadPending()

        assertEquals(1, run.signed)
        assertFalse(run.shouldRetry)
        val saved = dao.rows.getValue(1)
        assertEquals(UploadState.SIGNED.name, saved.uploadState)
        assertEquals("OK", saved.verdict)
        assertEquals(52.0, saved.pointsEarned, 0.0)
        assertEquals("run-1", saved.claimSessionHash)
        // 프로의 SUP 칸은 쓰지 않는다
        assertEquals("", saved.claimAmount)
        assertEquals(1, saved.uploadAttempts)
        assertEquals(true, uploads.recorded.value[saved.startedAt]?.levelUp)
        assertEquals("계정 번호로 보낸다(다른 계정이면 보내지 않게)", "user-1", recorder.users.single())
        assertEquals(1, signals)
        job.cancel()
    }

    @Test fun `본문 — 이름표는 계정 · 시작 시각으로 늘 같고, 경로 · 번개 글은 있을 때만`() {
        val body = Json.parseToJsonElement(LiteRunUploads.body(row(id = 1, flashPostId = 77))).jsonObject
        assertEquals(LiteRunLocal.clientId(OWNER, START), body.str("client_id"))
        assertEquals(LiteRunLocal.clientId(OWNER, START), LiteRunLocal.clientId(OWNER, START))
        assertTrue(LiteRunLocal.clientId(OWNER, START).length in 1..64)
        assertTrue(LiteRunLocal.clientId(OWNER, START) != LiteRunLocal.clientId("account:user-2", START))
        assertEquals("2023-11-14T22:13:20Z", body.str("started_at"))
        assertEquals(600L, body["active_sec"]!!.jsonPrimitive.long)
        assertEquals(2_000L, body["steps"]!!.jsonPrimitive.long)
        assertEquals("1500.0", body["distance_m"]!!.jsonPrimitive.content)
        assertEquals(TRACK, body.str("route"))
        assertEquals(77L, body["flash_post_id"]!!.jsonPrimitive.long)

        val solo = Json.parseToJsonElement(LiteRunUploads.body(row(id = 2, track = ""))).jsonObject
        assertNull(solo["route"])
        assertNull(solo["flash_post_id"])
    }

    @Test fun `서버에 함수가 없거나 라이트를 꺼 두었으면 거절로 굳히지 않고 기다린다`() = runBlocking {
        for (reason in listOf("Could not find the function public.lite_record_run(p) in the schema cache", "lite_disabled")) {
            val dao = FakeLiteDao(listOf(row(id = 1)))
            val api = LiteRunApi.softenMissing<LiteRunRecorded>(ServerResult.Rejected(reason))
            assertTrue(api is ServerResult.Retry)
            val run = LiteRunUploads(dao, FakeRecorder { api }, owner = { OWNER }).uploadPending()
            assertTrue(run.shouldRetry)
            assertEquals(UploadState.FAILED.name, dao.rows.getValue(1).uploadState)
        }
        // 잘못된 기록은 다시 보내도 같다 — 거절로 둔다(영영 다시 보내지 않게)
        val invalid = LiteRunApi.softenMissing<LiteRunRecorded>(ServerResult.Rejected("run_invalid"))
        assertTrue(invalid is ServerResult.Rejected)
        val dao = FakeLiteDao(listOf(row(id = 1)))
        val run = LiteRunUploads(dao, FakeRecorder { invalid }, owner = { OWNER }).uploadPending()
        assertEquals(1, run.rejected)
        assertEquals(UploadState.REJECTED.name, dao.rows.getValue(1).uploadState)
        // 로그인을 못 봤다 — 다시 로그인할 일
        assertTrue(LiteRunApi.softenMissing<Unit>(ServerResult.Rejected("로그인이 필요합니다")) is ServerResult.SignInRequired)
    }

    @Test fun `연달아 두 번 끊기면 멈추고, 로그인이 필요하면 대기열을 그대로 둔다`() = runBlocking {
        val dao = FakeLiteDao(listOf(row(id = 1, startedAt = START), row(id = 2, startedAt = START + 1), row(id = 3, startedAt = START + 2)))
        val retry = FakeRecorder { ServerResult.Retry("timeout") }
        val run = LiteRunUploads(dao, retry, owner = { OWNER }).uploadPending()
        assertEquals(2, retry.users.size)
        assertEquals(2, run.failed)
        assertEquals(UploadState.PENDING.name, dao.rows.getValue(3).uploadState)

        val fresh = FakeLiteDao(listOf(row(id = 1)))
        val blocked = LiteRunUploads(fresh, FakeRecorder { ServerResult.SignInRequired("다시 로그인") }, owner = { OWNER }).uploadPending()
        assertNotNull(blocked.blockedBy)
        assertEquals(UploadState.PENDING.name, fresh.rows.getValue(1).uploadState)
        assertEquals(0, fresh.rows.getValue(1).uploadAttempts)
    }

    @Test fun `손님 · 옛 기록 · 프로 줄은 라이트로 올리지 않는다`() = runBlocking {
        val recorder = FakeRecorder { ServerResult.Ok(answer()) }
        val guest = FakeLiteDao(listOf(row(id = 1, owner = "guest")))
        assertEquals(0, LiteRunUploads(guest, recorder, owner = { "guest" }).uploadPending().signed)
        // 질의가 잘못 프로 줄을 돌려주더라도(예전 판 · 실수) 라이트로 보내지 않는다
        val mixed = FakeLiteDao(listOf(row(id = 1, edition = RunEdition.PRO.name)), filter = false)
        assertEquals(0, LiteRunUploads(mixed, recorder, owner = { OWNER }).uploadPending().signed)
        assertTrue(recorder.users.isEmpty())
    }

    @Test fun `서버가 꺼져 있지 않은 빌드만 — 서버 주소가 없으면 시도하지 않는다`() = runBlocking {
        val dao = FakeLiteDao(listOf(row(id = 1)))
        val run = LiteRunUploads(dao, FakeRecorder(configured = false) { ServerResult.Ok(answer()) }, owner = { OWNER }).uploadPending()
        assertNotNull(run.blockedBy)
        assertEquals(UploadState.PENDING.name, dao.rows.getValue(1).uploadState)
    }

    // ── 폰이 무효로 본 러닝 ─────────────────────────────────────────

    @Test fun `폰이 무효로 본 까닭 — 가짜 위치 · 걸음 흉내 · 튄 구간, 아니면 올린다`() {
        assertEquals(LiteRunLocal.VOID_MOCK, LiteRunLocal.voidCode(mockLocation = true, simulated = false, rewardable = false))
        assertEquals(LiteRunLocal.VOID_SIMULATED, LiteRunLocal.voidCode(mockLocation = false, simulated = true, rewardable = false))
        assertEquals(LiteRunLocal.VOID_CHECK, LiteRunLocal.voidCode(mockLocation = false, simulated = false, rewardable = false))
        assertNull(LiteRunLocal.voidCode(mockLocation = false, simulated = false, rewardable = true))
    }

    // ── 3 · 2 · 1 ───────────────────────────────────────────────

    @Test fun `3 · 2 · 1 — 기록은 누른 순간, 숫자는 보이기만, 다 센 뒤 러닝이 켜졌을 때만 넘어간다`() {
        assertEquals(0L, LiteStartMotion.RECORD_AT)
        assertEquals(3, LiteStartMotion.digitAt(0))
        assertEquals(3, LiteStartMotion.digitAt(999))
        assertEquals(2, LiteStartMotion.digitAt(1_000))
        assertEquals(1, LiteStartMotion.digitAt(2_999))
        assertEquals(1, LiteStartMotion.digitAt(5_000))
        assertFalse(LiteStartMotion.done(2_999, active = true))
        assertFalse("켜지지 않은 러닝을 달리는 중처럼 보이지 않는다", LiteStartMotion.done(3_000, active = false))
        assertTrue(LiteStartMotion.done(3_000, active = true))
        // 떠났다 돌아오면 숫자를 이어 세지 않는다
        assertEquals(LiteStartMotion.END_AT, LiteStartMotion.afterAway(1_200))
        assertEquals(4_000L, LiteStartMotion.afterAway(4_000))
        assertTrue(LiteStartMotion.failed(1_000, active = false, refused = true))
        assertFalse(LiteStartMotion.failed(1_000, active = false, refused = false))
        assertTrue(LiteStartMotion.failed(LiteStartMotion.START_TIMEOUT_MS, active = false, refused = false))
        assertFalse(LiteStartMotion.failed(LiteStartMotion.START_TIMEOUT_MS, active = true, refused = false))
    }

    // ── 결과 ───────────────────────────────────────────────────

    @Test fun `결과의 포인트 — 서버가 받은 뒤에만 숫자, 받지 못하면 없음, 그 밖은 확인 중`() {
        assertEquals(LitePoints.Checking, LiteResultRules.points(null, null, null))
        assertEquals(LitePoints.Checking, LiteResultRules.points(UploadState.PENDING.name, "", 0.0))
        assertEquals(LitePoints.Checking, LiteResultRules.points(UploadState.FAILED.name, "", 0.0))
        assertEquals(LitePoints.Earned(52), LiteResultRules.points(UploadState.SIGNED.name, "OK", 52.0))
        assertEquals(LitePoints.Earned(0), LiteResultRules.points(UploadState.SIGNED.name, "OK", 0.0))
        assertEquals(LitePoints.None, LiteResultRules.points(UploadState.SIGNED.name, "VOID", 0.0))
        assertEquals(LitePoints.None, LiteResultRules.points(UploadState.REJECTED.name, "VOID", 0.0))

        assertTrue(LiteResultRules.arrived(5.0, 5.0))
        assertTrue(LiteResultRules.arrived(4.996, 5.0))
        assertFalse(LiteResultRules.arrived(4.9, 5.0))
        assertFalse(LiteResultRules.arrived(9.0, null))
        assertTrue(LiteResultRules.capReached(answer(todayPoints = 60, todayCap = 60)))
        assertFalse(LiteResultRules.capReached(answer(todayPoints = 52, todayCap = 60)))
        assertFalse(LiteResultRules.capReached(null))
    }

    @Test fun `화면 숫자 — 시간 · 페이스 · 거리 · 남은 시간`() {
        assertEquals("18:42", LiteRunText.clock(18 * 60 + 42))
        assertEquals("1:02:03", LiteRunText.clock(3723))
        assertEquals("6'09\"", LiteRunText.pace(3.04, 1122))
        assertNull("50m 전엔 페이스가 튄다", LiteRunText.pace(0.04, 60))
        assertNull(LiteRunText.pace(0.1, 3600))
        assertEquals("3.04", LiteRunText.km(3.0449))
        assertEquals("5", LiteRunText.goal(5.0))
        assertEquals("2:40", LiteRunText.countdown(160_000))
        assertEquals("0:01", LiteRunText.countdown(1))
        assertEquals("0:00", LiteRunText.countdown(-5_000))
    }

    // ── 도구 ────────────────────────────────────────────────────

    private class FakeLiteDao(rows: List<WalkSessionEntity>, private val filter: Boolean = true) : LiteRunDao {
        val rows = rows.associateBy { it.id }.toMutableMap()

        override suspend fun pendingUploads(owner: String, limit: Int): List<WalkSessionEntity> = rows.values
            .filter { !filter || it.edition == RunEdition.LITE.name }
            .filter { it.recordingOwner == owner && it.uploadState in setOf("PENDING", "FAILED") && (it.steps > 0 || it.durationSec > 0) }
            .sortedWith(compareBy({ it.uploadAttemptedAt }, { it.startedAt }))
            .take(limit)

        override suspend fun update(session: WalkSessionEntity) {
            rows[session.id] = session
        }

        override fun observeRun(owner: String, startedAt: Long): Flow<WalkSessionEntity?> =
            flowOf(rows.values.firstOrNull { it.startedAt == startedAt })

        override fun observePending(owner: String): Flow<List<WalkSessionEntity>> = flowOf(rows.values.toList())

        override suspend fun deleteFor(owner: String): Int {
            val gone = rows.values.filter { it.edition == RunEdition.LITE.name && it.recordingOwner == owner }.map { it.id }
            gone.forEach { rows.remove(it) }
            return gone.size
        }
    }

    private class FakeRecorder(
        private val configured: Boolean = true,
        private val reply: (String) -> ServerResult<LiteRunRecorded>,
    ) : LiteRunRecorder {
        val users = mutableListOf<String>()
        override val isConfigured: Boolean get() = configured
        override suspend fun recordRun(body: String, expectedUserId: String): ServerResult<LiteRunRecorded> {
            users += expectedUserId
            return reply(body)
        }
    }

    private fun kotlinx.coroutines.CoroutineScope.launchCollect(uploads: LiteRunUploads, onSignal: () -> Unit) =
        launch(start = kotlinx.coroutines.CoroutineStart.UNDISPATCHED) { uploads.changed.collect { onSignal() } }

    private fun answer(points: Int = 30, levelUp: Boolean = false, level: Int = 1, todayPoints: Int = points, todayCap: Int = 60) =
        LiteRunRecorded(
            ok = true, runId = "run-1", points = points, todayPoints = todayPoints, todayCap = todayCap, level = level,
            levelUp = levelUp, verdict = "OK", reason = "",
        )

    private fun row(
        id: Long = 0,
        startedAt: Long = START,
        owner: String = OWNER,
        edition: String? = RunEdition.LITE.name,
        flashPostId: Long = 0,
        track: String = TRACK,
    ): WalkSessionEntity {
        val base = WalkSessionEntity(
            id = id, startedAt = startedAt, endedAt = startedAt + 600_000L, steps = 2_000, durationSec = 600,
            distanceMeters = 1_500.0, calories = 90.0, pointsEarned = 0.0, recordingOwner = owner, track = track,
            flashPostId = flashPostId,
        )
        return if (edition == null) base else base.copy(edition = edition)
    }

    private fun JsonObject.str(key: String): String = get(key)!!.jsonPrimitive.content

    private fun root(): java.io.File = listOf(java.io.File("."), java.io.File("app")).first { java.io.File(it, "src/main/java").exists() }

    private fun source(path: String): String = java.io.File(root(), "src/main/java/com/stepup/android/$path").readText()

    /** DAO 이름 → (함수 이름, 질의 글) — @Database 처럼 실행 중에는 질의를 읽을 수 없어(BINARY 보존) 원본에서 읽는다 */
    private fun daoQueries(dao: String, file: String = "data/local/Daos.kt"): List<Pair<String, String>> {
        val text = source(file)
        val start = text.indexOf("interface $dao {")
        check(start >= 0) { "$dao 를 찾지 못했다" }
        var depth = 0
        var end = start
        for (i in text.indexOf('{', start) until text.length) {
            if (text[i] == '{') depth++
            if (text[i] == '}') { depth--; if (depth == 0) { end = i; break } }
        }
        val body = text.substring(start, end)
        return Regex("""@Query\((.*?)\)\s*\n\s*(?:suspend\s+)?fun\s+(\w+)""", RegexOption.DOT_MATCHES_ALL).findAll(body)
            .map { it.groupValues[2] to it.groupValues[1] }.toList()
    }

    private companion object {
        const val OWNER = "account:user-1"
        const val START = 1_700_000_000_000L
        const val TRACK = "37.526312,126.930145,1700000000000;37.526447,126.930145,1700000005000"
    }
}
