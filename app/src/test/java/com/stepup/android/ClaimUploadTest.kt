package com.stepup.android

import com.stepup.android.data.local.GROUP_UPLOAD_HOLD_ATTEMPTS
import com.stepup.android.data.local.UploadState
import com.stepup.android.data.local.CrewDistance
import com.stepup.android.data.local.RunRecordRow
import com.stepup.android.data.local.WalkSessionDao
import com.stepup.android.data.local.WalkSessionEntity
import com.stepup.android.data.remote.ServerResult
import com.stepup.android.data.remote.SessionRecorded
import com.stepup.android.data.repo.ClaimRepository
import com.stepup.android.data.repo.SessionRecorder
import com.stepup.android.domain.RunTrack
import com.stepup.android.domain.TrackPoint
import com.stepup.android.domain.coaching.CoachRun
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.runBlocking
import kotlinx.serialization.decodeFromString
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.Json
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/**
 * 세션을 서버로 올리는 규칙.
 *
 * 여기서 가장 중요한 것은 "다시 시도할 일"과 "포기할 일"을 가르는 선이다.
 * 지하철에서 못 보낸 러닝을 포기하면 사용자가 정당하게 뛴 기록을 잃고,
 * 서버가 거절한 세션을 계속 보내면 배터리를 태운다. 둘 다 실기기에서만
 * 드러나는 종류의 버그라, 규칙 자체를 여기서 못 박는다.
 */
class ClaimUploadTest {

    // ── 도구 ────────────────────────────────────────────────────────────

    private class FakeDao(sessions: List<WalkSessionEntity>) : WalkSessionDao {
        val rows = sessions.associateBy { it.id }.toMutableMap()
        override fun observeVerifiedSessions() = flowOf(rows.values.filter {
            it.uploadState == UploadState.SIGNED.name && it.verdict !in setOf("FLAGGED", "VOID")
        })
        override fun observeRunTotals() = flowOf(com.stepup.android.data.local.RunTotals(
            rows.size, rows.values.sumOf { it.distanceMeters },
        ))

        override suspend fun insert(session: WalkSessionEntity) {
            rows[session.id] = session
        }

        override suspend fun update(session: WalkSessionEntity) {
            rows[session.id] = session
        }

        override suspend fun pendingUploads(limit: Int, owner: String): List<WalkSessionEntity> =
            rows.values
                // 실제 질의처럼 프로 러닝만(PRO_RUNS — 라이트 러닝은 LiteRunUploads 가 따로 올린다)
                .filter { it.edition == com.stepup.android.domain.RunEdition.PRO.name }
                .filter { it.recordingOwner == owner }
                .filter { it.uploadState in setOf(UploadState.PENDING.name, UploadState.FAILED.name) }
                .filter { it.track.isNotEmpty() && it.steps > 0 }
                // 실제 질의와 같은 차례 — 아직 몇 번 안 실패한 모임 러닝이 맨 앞(오래된 것부터), 나머지는 시도한 때 · 시작한 때 순
                .sortedWith(
                    compareBy<WalkSessionEntity>(
                        { if (heldFirst(it)) 0 else 1 },
                        { if (heldFirst(it)) 0L else it.uploadAttemptedAt },
                        { it.startedAt },
                    ),
                )
                .take(limit)

        private fun heldFirst(row: WalkSessionEntity) =
            (row.crewId.isNotEmpty() || row.partySize > 1) && row.uploadAttempts < GROUP_UPLOAD_HOLD_ATTEMPTS

        override fun observeRecent(limit: Int): Flow<List<WalkSessionEntity>> = flowOf(rows.values.toList())
        override fun observeSessionCount(): Flow<Int> = flowOf(rows.size)
        override fun observeDurationSince(fromMillis: Long): Flow<Long> = flowOf(0L)
        override fun observeRecentFor(owner: String, limit: Int): Flow<List<WalkSessionEntity>> = observeRecent(limit)
        override fun observeSessionCountFor(owner: String): Flow<Int> = observeSessionCount()
        override fun observeRunTotalsFor(owner: String) = observeRunTotals()
        override fun observeRunStepsFor(owner: String) = flowOf(0L)
        override fun observeLongestMetersFor(owner: String): Flow<Double> = flowOf(rows.values.maxOfOrNull { it.distanceMeters } ?: 0.0)
        override fun observeLatestFor(owner: String): Flow<WalkSessionEntity?> = flowOf(rows.values.maxByOrNull { it.startedAt })
        override fun observeDurationSinceFor(owner: String, fromMillis: Long): Flow<Long> = observeDurationSince(fromMillis)
        override fun observeRunTotalsSinceFor(owner: String, fromMillis: Long) = observeRunTotals()
        override fun observePendingUploadCount(): Flow<Int> = flowOf(pendingCount())
        override fun observePendingUploadCountFor(owner: String): Flow<Int> = flowOf(pendingCount())

        // 내 러닝 기록 — 이 테스트는 쓰지 않는다
        override fun hasArchivedRuns() = flowOf(rows.values.any { it.recordingOwner == "legacy" })
        override fun archivedRuns(limit: Int) =
            flowOf(emptyList<com.stepup.android.data.local.ArchivedRun>())
        override fun observeRecordRows(owner: String, from: Long, until: Long, limit: Int) =
            flowOf(emptyList<com.stepup.android.data.local.RunRecordRow>())
        override fun observeRecordTotals(owner: String, from: Long, until: Long) =
            flowOf(com.stepup.android.data.local.RecordTotals(0, 0.0, 0, 0.0, 0, 0))
        override fun observeRunMarks(owner: String, from: Long, until: Long) =
            flowOf(emptyList<com.stepup.android.domain.RunMark>())
        override fun observeRecord(owner: String, id: Long): Flow<WalkSessionEntity?> = flowOf(rows[id])
        override fun observeFirstRecordAt(owner: String): Flow<Long?> = flowOf(rows.values.minOfOrNull { it.startedAt })
        override suspend fun trackOf(owner: String, id: Long): String? = rows[id]?.track
        override suspend fun idForStart(owner: String, startedAt: Long): Long? =
            rows.values.filter { it.startedAt == startedAt }.maxOfOrNull { it.id }
        override suspend fun deleteRecord(owner: String, id: Long): Int = if (rows.remove(id) != null) 1 else 0
        override suspend fun signedWithFollowUp(owner: String, marker: String, limit: Int): List<WalkSessionEntity> =
            rows.values.filter { it.recordingOwner == owner && it.uploadState == UploadState.SIGNED.name && it.uploadError == marker }
                .sortedBy { it.startedAt }.take(limit)
        override suspend fun countFor(owner: String): Int = rows.values.count { it.recordingOwner == owner && it.recordingOwner != "legacy" }
        override suspend fun pendingSince(owner: String, since: Long): Int = rows.values.count {
            it.recordingOwner == owner && it.uploadState in setOf("PENDING", "FAILED") && it.steps > 0 && it.endedAt >= since
        }

        override suspend fun crewDistances(fromMillis: Long): List<CrewDistance> =
            rows.values
                .filter { it.crewId.isNotEmpty() && it.startedAt >= fromMillis }
                .groupBy { it.crewId }
                .map { (crewId, runs) ->
                    CrewDistance(crewId, runs.sumOf { it.distanceMeters }, runs.size)
                }

        // AI 코칭 — 실제 질의와 같은 거르기(이 계정의 기록만, 거리 · 시간이 있는 것)
        override fun observeCoachRuns(owner: String, from: Long, until: Long): Flow<List<CoachRun>> = flowOf(
            rows.values.filter { it.recordingOwner == owner && it.startedAt >= from && it.startedAt < until && it.distanceMeters > 0 && it.durationSec > 0 }
                .map { CoachRun(it.id, it.startedAt, it.distanceMeters, it.durationSec) },
        )

        override fun observeCoachRows(owner: String, limit: Int): Flow<List<RunRecordRow>> = flowOf(
            rows.values.filter { it.recordingOwner == owner && it.distanceMeters > 0 && it.durationSec > 0 }
                .sortedWith(compareByDescending<WalkSessionEntity> { it.startedAt }.thenByDescending { it.id })
                .take(limit)
                .map { RunRecordRow(it.id, it.startedAt, it.endedAt, it.durationSec, it.distanceMeters, it.steps, it.uploadState, it.track.isNotEmpty()) },
        )

        override fun observeCoachRecord(owner: String, id: Long): Flow<WalkSessionEntity?> =
            flowOf(rows[id]?.takeIf { it.recordingOwner == owner })

        override suspend fun recentSignedWithLaps(owner: String, since: Long, limit: Int): List<WalkSessionEntity> =
            rows.values.filter {
                it.recordingOwner == owner && it.uploadState == UploadState.SIGNED.name && it.laps.isNotEmpty() &&
                    it.distanceMeters > 0 && it.startedAt >= since
            }.sortedByDescending { it.startedAt }.take(limit)

        private fun pendingCount() = rows.values.count {
            it.uploadState in setOf(UploadState.PENDING.name, UploadState.FAILED.name) && it.track.isNotEmpty()
        }
    }

    private class FakeRecorder(
        override val isConfigured: Boolean = true,
        /** 뒤 일(크루 표시 · 코스 기록)의 답 — 기본은 바로 끝난다 */
        var followUpAnswer: (WalkSessionEntity) -> ServerResult<Unit> = { ServerResult.Ok(Unit) },
        private val answer: (WalkSessionEntity) -> ServerResult<SessionRecorded>,
    ) : SessionRecorder {
        val seen = mutableListOf<WalkSessionEntity>()
        val followed = mutableListOf<WalkSessionEntity>()
        override suspend fun record(session: WalkSessionEntity): ServerResult<SessionRecorded> {
            seen += session
            return answer(session)
        }

        override suspend fun followUp(session: WalkSessionEntity): ServerResult<Unit> {
            followed += session
            return followUpAnswer(session)
        }
    }

    /**
     * 5초 간격 15m — 시속 10.8km 의 조깅.
     *
     * 이 좌표는 어테스터의 `app-payload.test.js` 가 같은 값으로 들고 있다.
     * 두 파일이 같은 본문을 보고 있어야 "앱이 보내는 것을 서버가 읽는다"가
     * 검증된다. 한쪽을 고치면 다른 쪽도 고친다.
     */
    private val track = RunTrack.encode(
        listOf(
            TrackPoint(37.526_312, 126.930_145, 1_700_000_000_000L),
            TrackPoint(37.526_447, 126.930_145, 1_700_000_005_000L),
        ),
    )

    private fun session(
        id: Long,
        startedAt: Long = 1_700_000_000_000L,
        steps: Int = 2_000,
        track: String = this.track,
        state: UploadState = UploadState.PENDING,
        partySize: Int = 1,
        crewId: String = "",
        uploadAttempts: Int = 0,
    ) = WalkSessionEntity(
        id = id,
        startedAt = startedAt,
        endedAt = startedAt + 600_000L,
        steps = steps,
        durationSec = 600,
        distanceMeters = 1_500.0,
        calories = 90.0,
        pointsEarned = 20.0,
        track = track,
        boostBps = 1_200,
        partySize = partySize,
        crewId = crewId,
        uploadAttempts = uploadAttempts,
        uploadState = state.name,
    )

    private val okAnswer: (WalkSessionEntity) -> ServerResult<SessionRecorded> = {
        ServerResult.Ok(
            SessionRecorded(
                sessionId = 7,
                verdict = "CLEAN",
                pointsAwarded = 24.64,
                balance = 24.64,
            ),
        )
    }

    private fun repo(dao: FakeDao, recorder: SessionRecorder) =
        ClaimRepository(dao, recorder, now = { 42L })

    // ── 시작도 못 하는 경우 ──────────────────────────────────────────────

    @Test
    fun `서버 주소가 없으면 시도하지 않고 세션을 그대로 둔다`() = runBlocking {
        val dao = FakeDao(listOf(session(1)))
        val run = repo(dao, FakeRecorder(isConfigured = false) { okAnswer(it) }).uploadPending()

        assertNotNull("이유를 말해 줘야 한다", run.blockedBy)
        assertEquals(UploadState.PENDING.name, dao.rows.getValue(1L).uploadState)
        assertEquals("시도 횟수를 축내면 안 된다", 0, dao.rows.getValue(1L).uploadAttempts)
    }

    @Test
    fun `다시 로그인이 필요하면 대기열을 건드리지 않고 물러난다`() = runBlocking {
        // 여기서 세션을 실패로 찍으면 시도 횟수만 오른다. 사용자가 로그인하면
        // 그대로 다시 올라가야 한다.
        val dao = FakeDao(listOf(session(1)))
        val run = repo(dao, FakeRecorder { ServerResult.SignInRequired("로그인이 만료되었습니다") })
            .uploadPending()

        assertNotNull(run.blockedBy)
        assertEquals(UploadState.PENDING.name, dao.rows.getValue(1L).uploadState)
        assertEquals(0, dao.rows.getValue(1L).uploadAttempts)
    }

    // ── 정상 경로 ───────────────────────────────────────────────────────

    @Test
    fun `서버가 기록하면 서버가 정한 금액으로 덮는다`() = runBlocking {
        val dao = FakeDao(listOf(session(1)))
        val run = repo(dao, FakeRecorder { okAnswer(it) }).uploadPending()

        assertEquals(1, run.signed)
        val row = dao.rows.getValue(1L)
        assertEquals(UploadState.SIGNED.name, row.uploadState)
        assertEquals("CLEAN", row.verdict)
        // 앱이 화면에 보여준 값이 아니라 서버가 계산한 값이 남아야 한다.
        assertEquals("24.64", row.claimAmount)
        assertEquals("", row.uploadError)
    }

    @Test
    fun `정산 시점에 저장해 둔 부스트와 파티 인원을 그대로 보낸다`() = runBlocking {
        val dao = FakeDao(listOf(session(1, partySize = 2)))
        val recorder = FakeRecorder { okAnswer(it) }
        repo(dao, recorder).uploadPending()

        val sent = recorder.seen.single()
        // 지금 신고 있는 신발이 아니라 그때 신고 있던 신발의 값이어야 한다.
        assertEquals(1_200, sent.boostBps)
        assertEquals(2, sent.partySize)
        assertEquals(2_000, sent.steps)
    }

    @Test
    fun `오래된 세션부터 보낸다 - 청구 창이 7일이라 순서가 곧 손실이다`() = runBlocking {
        val dao = FakeDao(
            listOf(
                session(1, startedAt = 3_000_000_000_000L),
                session(2, startedAt = 1_000_000_000_000L),
                session(3, startedAt = 2_000_000_000_000L),
            ),
        )
        val recorder = FakeRecorder { okAnswer(it) }
        repo(dao, recorder).uploadPending()

        assertEquals(
            listOf(1_000_000_000_000L, 2_000_000_000_000L, 3_000_000_000_000L),
            recorder.seen.map { it.startedAt },
        )
    }

    // ── 갈림길: 다시 시도할 일과 포기할 일 ───────────────────────────────

    @Test
    fun `서버가 거절하면 다시 보내지 않는다`() = runBlocking {
        val dao = FakeDao(listOf(session(1)))
        val run = repo(dao, FakeRecorder { ServerResult.Rejected("러닝으로 확인되지 않았습니다") })
            .uploadPending()

        assertEquals(1, run.rejected)
        val row = dao.rows.getValue(1L)
        assertEquals(UploadState.REJECTED.name, row.uploadState)
        assertEquals("러닝으로 확인되지 않았습니다", row.uploadError)
        assertTrue("거절된 세션은 대기열에서 빠져야 한다", dao.pendingUploads(10).isEmpty())
    }

    @Test
    fun `통신이 끊기면 다시 시도할 수 있게 남겨 둔다`() = runBlocking {
        val dao = FakeDao(listOf(session(1)))
        val run = repo(dao, FakeRecorder { ServerResult.Retry("통신 실패") }).uploadPending()

        assertEquals(1, run.failed)
        assertTrue("일꾼이 다시 깨어나야 한다", run.shouldRetry)
        val row = dao.rows.getValue(1L)
        assertEquals(UploadState.FAILED.name, row.uploadState)
        assertEquals(1, row.uploadAttempts)
        assertTrue("다음 차례에 다시 집어야 한다", dao.pendingUploads(10).any { it.id == 1L })
    }

    @Test
    fun `연달아 두 번 끊기면 남은 세션은 건드리지 않는다`() = runBlocking {
        // 연결이 멈췄으면 연달아 보내봐야 다 실패한다. 시도 횟수만 축내고 배터리를 태운다.
        val dao = FakeDao((1L..5L).map { session(it, startedAt = 1_000_000_000_000L + it) })
        val recorder = FakeRecorder { ServerResult.Retry("통신 실패") }
        val run = repo(dao, recorder).uploadPending()

        assertEquals("두 번만 시도해야 한다", 2, recorder.seen.size)
        assertEquals(2, run.failed)
        assertEquals(3, dao.rows.values.count { it.uploadState == UploadState.PENDING.name })
    }

    @Test
    fun `가장 오래된 러닝 하나만 계속 실패해도 뒤의 러닝은 올라간다`() = runBlocking {
        // 예전엔 첫 실패에서 멈춰, 그 하나가 계속 실패하면 뒤의 러닝이 모두 기다리다 서버의 7일 기한을 넘겼다
        val dao = FakeDao((1L..4L).map { session(it, startedAt = 1_000_000_000_000L + it) })
        val recorder = FakeRecorder { if (it.id == 1L) ServerResult.Retry("서버 오류") else okAnswer(it) }
        val run = repo(dao, recorder).uploadPending()

        assertEquals(3, run.signed)
        assertEquals(1, run.failed)
        assertEquals(UploadState.FAILED.name, dao.rows.getValue(1L).uploadState)
        assertTrue("일꾼이 다시 깨어나야 한다", run.shouldRetry)
    }

    @Test
    fun `오래된 러닝 둘이 계속 실패해도 다음 차례에는 뒤의 러닝이 먼저 올라간다`() = runBlocking {
        // 연달아 둘이 끊기면 그 차례는 멈춘다. 다음 차례에도 같은 둘부터 집으면 뒤의 러닝이 영영 기다렸다
        val dao = FakeDao((1L..4L).map { session(it, startedAt = 1_000_000_000_000L + it) })
        val recorder = FakeRecorder { if (it.id <= 2L) ServerResult.Retry("서버 오류") else okAnswer(it) }
        var clock = 2_000_000_000_000L
        val repo = ClaimRepository(dao, recorder, now = { clock })

        val first = repo.uploadPending()
        assertEquals(0, first.signed)
        assertEquals(2, first.failed)

        clock += 60_000
        val second = repo.uploadPending()
        assertEquals(listOf(1L, 2L, 3L, 4L), recorder.seen.take(4).map { it.id })
        assertEquals(2, second.signed)
        assertEquals(UploadState.SIGNED.name, dao.rows.getValue(3L).uploadState)
        assertEquals(UploadState.SIGNED.name, dao.rows.getValue(4L).uploadState)
    }

    // ── 모임(크루 · 번개) 러닝은 다른 러닝보다 먼저(2026-11-18 함께 뛰기 점검) ─────────────
    //
    // 서버는 그 방의 러닝을 출발 시각으로 찾는다. 모임 러닝이 올라가기 전에 가까운 때의 다른 러닝이 먼저 기록되면 그 러닝이
    // 방의 러닝(크루 보상 · 인원 보너스)이 되고, 진짜 모임 러닝은 혼자 러닝으로 정산됐다(개인 에너지 · 신발 내구도를 썼다).

    @Test
    fun `모임 러닝은 먼저 실패했어도 뒤에 끝난 혼자 러닝보다 먼저 올린다`() = runBlocking {
        // 크루 러닝(1)이 한 번 끊긴 뒤 혼자 러닝(2)을 끝냈다 — 예전 차례(시도한 때 순)면 2 가 먼저 올라갔다
        val crew = session(1, startedAt = 1_000_000_000_000L, partySize = 2, crewId = "crew-1", state = UploadState.FAILED, uploadAttempts = 1)
            .copy(uploadAttemptedAt = 1_000_000_700_000L)
        val solo = session(2, startedAt = 1_000_000_300_000L)
        val dao = FakeDao(listOf(solo, crew))
        val recorder = FakeRecorder { okAnswer(it) }
        repo(dao, recorder).uploadPending()

        assertEquals(listOf(1L, 2L), recorder.seen.map { it.id })
    }

    @Test
    fun `모임 러닝이 끊기면 그 차례는 멈추고 뒤의 러닝을 먼저 올리지 않는다`() = runBlocking {
        val dao = FakeDao(
            listOf(
                session(1, startedAt = 1_000_000_000_000L, partySize = 3),
                session(2, startedAt = 1_000_000_300_000L),
                session(3, startedAt = 1_000_000_900_000L),
            ),
        )
        val recorder = FakeRecorder { if (it.id == 1L) ServerResult.Retry("통신 실패") else okAnswer(it) }
        val run = repo(dao, recorder).uploadPending()

        assertEquals("모임 러닝만 시도해야 한다", listOf(1L), recorder.seen.map { it.id })
        assertEquals(0, run.signed)
        assertEquals(1, run.failed)
        assertTrue("일꾼이 다시 깨어나야 한다", run.shouldRetry)
        assertEquals(UploadState.PENDING.name, dao.rows.getValue(2L).uploadState)
        assertEquals(UploadState.PENDING.name, dao.rows.getValue(3L).uploadState)
    }

    @Test
    fun `여러 번 실패한 모임 러닝은 뒤의 러닝을 더 막지 않는다`() = runBlocking {
        // 계속 실패하는 모임 러닝 하나가 뒤의 러닝을 서버의 7일 기한까지 붙잡지 않게 — 몇 번 뒤에는 다른 러닝처럼 뒤에 선다
        val stuck = session(
            1, startedAt = 1_000_000_000_000L, partySize = 2, crewId = "crew-1",
            state = UploadState.FAILED, uploadAttempts = GROUP_UPLOAD_HOLD_ATTEMPTS,
        ).copy(uploadAttemptedAt = 1_000_000_700_000L)
        val dao = FakeDao(listOf(stuck, session(2, startedAt = 1_000_000_300_000L), session(3, startedAt = 1_000_000_900_000L)))
        val recorder = FakeRecorder { if (it.id == 1L) ServerResult.Retry("서버 오류") else okAnswer(it) }
        val run = repo(dao, recorder).uploadPending()

        assertEquals(listOf(2L, 3L, 1L), recorder.seen.map { it.id })
        assertEquals(2, run.signed)
        assertEquals(1, run.failed)
    }

    @Test
    fun `이미 서명받은 세션은 다시 보내지 않는다`() = runBlocking {
        val dao = FakeDao(listOf(session(1, state = UploadState.SIGNED)))
        val recorder = FakeRecorder { okAnswer(it) }
        val run = repo(dao, recorder).uploadPending()

        assertTrue(recorder.seen.isEmpty())
        assertEquals(0, run.signed)
    }

    @Test
    fun `실패했던 세션은 다음 차례에 다시 집는다`() = runBlocking {
        val dao = FakeDao(listOf(session(1, state = UploadState.FAILED)))
        val run = repo(dao, FakeRecorder { okAnswer(it) }).uploadPending()

        assertEquals(1, run.signed)
        assertEquals(UploadState.SIGNED.name, dao.rows.getValue(1L).uploadState)
    }

    // ── 뒤 일(크루 표시 · 코스 기록)은 확인과 따로(2026-10-17 점검) ─────────────
    //
    // 예전엔 기록이 끝난 뒤 크루 표시 · 코스 기록이 끊기면 러닝이 FAILED 로 남았다. 서버는 이미 기록 · 지급했는데 결과는
    // "정산 대기"였고, 일꾼의 기다림이 몇 시간까지 늘어 뒤에 끝낸 러닝까지 늦게 올라갔다.

    @Test
    fun `뒤 일이 끊겨도 서버가 기록한 러닝은 바로 확인으로 적는다`() = runBlocking {
        val dao = FakeDao(listOf(session(1)))
        val recorder = FakeRecorder(followUpAnswer = { ServerResult.Retry("통신 실패") }) { okAnswer(it) }
        val run = repo(dao, recorder).uploadPending()

        assertEquals(1, run.signed)
        assertEquals(0, run.failed)
        assertFalse("뒤 일 때문에 일꾼을 다시 깨우지 않는다", run.shouldRetry)
        val row = dao.rows.getValue(1L)
        assertEquals(UploadState.SIGNED.name, row.uploadState)
        assertEquals("24.64", row.claimAmount)
        assertEquals("다시 낼 표시가 남는다", ClaimRepository.FOLLOW_UP_PENDING, row.uploadError)
        assertEquals("이번 차례에는 한 번만 낸다", 1, recorder.followed.size)
    }

    @Test
    fun `남은 뒤 일은 다음 차례에 따로 내고 러닝은 다시 올리지 않는다`() = runBlocking {
        val dao = FakeDao(listOf(session(1)))
        val recorder = FakeRecorder(followUpAnswer = { ServerResult.Retry("통신 실패") }) { okAnswer(it) }
        val repo = repo(dao, recorder)
        repo.uploadPending()

        recorder.followUpAnswer = { ServerResult.Ok(Unit) }
        val second = repo.uploadPending()

        assertEquals("확인받은 러닝은 다시 올리지 않는다", 1, recorder.seen.size)
        assertEquals(0, second.signed)
        assertEquals(2, recorder.followed.size)
        assertEquals(UploadState.SIGNED.name, dao.rows.getValue(1L).uploadState)
        assertEquals("", dao.rows.getValue(1L).uploadError)

        // 끝난 뒤 일은 다시 내지 않는다
        repo.uploadPending()
        assertEquals(2, recorder.followed.size)
    }

    @Test
    fun `앱을 다시 켜도 남은 뒤 일을 다시 낸다`() = runBlocking {
        val dao = FakeDao(listOf(session(1)))
        repo(dao, FakeRecorder(followUpAnswer = { ServerResult.Retry("통신 실패") }) { okAnswer(it) }).uploadPending()

        // 새 프로세스의 저장소 — 표시는 그 러닝의 줄에 남아 있다
        val recorder = FakeRecorder { okAnswer(it) }
        repo(dao, recorder).uploadPending()

        assertTrue(recorder.seen.isEmpty())
        assertEquals(listOf(1L), recorder.followed.map { it.id })
        assertEquals("", dao.rows.getValue(1L).uploadError)
    }

    @Test
    fun `확인받은 러닝은 뒤 일을 다시 내도 한 번만 알린다`() = runBlocking {
        val dao = FakeDao(listOf(session(1), session(2, startedAt = 1_700_000_100_000L)))
        val recorder = FakeRecorder(followUpAnswer = { ServerResult.Retry("통신 실패") }) { okAnswer(it) }
        val announced = mutableListOf<Long>()
        val repo = ClaimRepository(dao, recorder, now = { 42L }, onSigned = { announced += it })

        repo.uploadPending()
        recorder.followUpAnswer = { ServerResult.Ok(Unit) }
        repo.uploadPending()
        repo.uploadPending()

        assertEquals(listOf(1_700_000_000_000L, 1_700_000_100_000L), announced.sorted())
        assertTrue(dao.rows.values.all { it.uploadState == UploadState.SIGNED.name && it.uploadError == "" })
    }

    // ── 목표 보너스는 러닝을 시작한 날마다(0068) — 확인받은 러닝의 시작 시각만 넘긴다 ─────────────

    @Test
    fun `확인받은 러닝의 시작 시각만 onSigned 로 넘긴다`() = runBlocking {
        val dao = FakeDao(
            listOf(
                session(1, startedAt = 1_700_000_000_000L),
                session(2, startedAt = 1_700_000_100_000L),
                session(3, startedAt = 1_700_000_200_000L),
            ),
        )
        val recorder = FakeRecorder { if (it.id == 2L) ServerResult.Rejected("러닝으로 확인되지 않았습니다") else okAnswer(it) }
        val announced = mutableListOf<List<Long>>()
        ClaimRepository(dao, recorder, now = { 42L }, onSigned = { announced.add(it) }).uploadPending()

        assertEquals("한 번, 거절된 러닝은 빼고", listOf(listOf(1_700_000_000_000L, 1_700_000_200_000L)), announced)
    }

    @Test
    fun `다시 로그인해야 해서 멈춰도 그 전에 확인받은 러닝은 넘긴다`() = runBlocking {
        val dao = FakeDao(listOf(session(1, startedAt = 1_700_000_000_000L), session(2, startedAt = 1_700_000_100_000L)))
        val recorder = FakeRecorder { if (it.id == 2L) ServerResult.SignInRequired("로그인이 만료되었습니다") else okAnswer(it) }
        val announced = mutableListOf<List<Long>>()
        ClaimRepository(dao, recorder, now = { 42L }, onSigned = { announced.add(it) }).uploadPending()

        assertEquals(listOf(listOf(1_700_000_000_000L)), announced)
    }
}
