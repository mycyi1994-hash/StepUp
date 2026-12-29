package com.stepup.android.data.local

import androidx.room.Dao
import androidx.room.Delete
import androidx.room.Insert
import androidx.room.OnConflictStrategy
import androidx.room.Query
import androidx.room.Transaction
import androidx.room.Update
import androidx.room.Upsert
import kotlinx.coroutines.flow.Flow

@Dao
interface StepDao {

    @Upsert
    suspend fun upsert(day: DailyStepsEntity)

    @Query("SELECT * FROM daily_steps WHERE epochDay >= :fromDay ORDER BY epochDay ASC")
    fun observeSince(fromDay: Long): Flow<List<DailyStepsEntity>>

    @Query("SELECT * FROM daily_steps WHERE epochDay = :day")
    suspend fun byDay(day: Long): DailyStepsEntity?

    @Query("SELECT COALESCE(SUM(steps), 0) FROM daily_steps")
    fun observeTotalSteps(): Flow<Long>

    @Query("SELECT COALESCE(SUM(steps), 0) FROM daily_steps WHERE epochDay >= :fromDay")
    fun observeStepsSince(fromDay: Long): Flow<Long>
}

/**
 * 걸음 0 인 러닝을 올리기 시작한 때(epoch ms, 2026-10-19 00:00 한국 시각) — 신발은 켜 둔 시간만큼 닳는다(서버 0068).
 * 그 전에 시작한 걸음 0 러닝은 예전처럼 올리지 않는다 — 업데이트하자마자 지난 며칠의 걸음 0 러닝이 한꺼번에 올라가 신발을 닳게 하지 않게.
 */
const val ZERO_STEP_UPLOAD_FROM_MS = 1_792_335_600_000L

/**
 * 모임(크루 · 번개)에서 출발한 러닝을 다른 러닝보다 먼저 올리는 횟수 — 이만큼 실패하기 전까지는 먼저 올리고, 끊기면 그 차례를 멈춘다
 * ([com.stepup.android.data.repo.ClaimRepository]). 서버는 그 방의 러닝을 출발 시각으로 찾는다 — 그 러닝이 올라가기 전에 가까운 때의
 * 다른 러닝이 먼저 기록되면 그 러닝이 방의 러닝(크루 보상 · 인원 보너스)이 되고, 진짜 모임 러닝은 혼자 러닝으로 정산됐다(2026-11-18).
 * 이 횟수를 넘겨 계속 실패하는 모임 러닝은 다른 러닝처럼 시도한 때 순으로 뒤에 선다(뒤의 러닝을 영영 막지 않게).
 */
const val GROUP_UPLOAD_HOLD_ATTEMPTS = 6

/**
 * 프로 러닝만(2026-12-01 라이트 / 프로) — [WalkSessionDao] 의 모든 질의가 이 조건으로 시작한다. 라이트 러닝(edition = 'LITE')은
 * 프로의 내 기록 · 홈 걸음 · 순위 · 코칭 · 올리기(record_session)에 섞이지 않는다 — 라이트 줄은 [LiteRunDao] 만 읽는다.
 * 새 질의를 더하면 이 조건을 함께 건다(LiteRunFilterTest 가 원본을 읽어 지킨다).
 */
const val PRO_RUNS = "edition = 'PRO'"

@Dao
interface WalkSessionDao {

    @Insert
    suspend fun insert(session: WalkSessionEntity)

    @Query("SELECT * FROM walk_sessions WHERE $PRO_RUNS ORDER BY startedAt DESC LIMIT :limit")
    fun observeRecent(limit: Int): Flow<List<WalkSessionEntity>>

    @Query("SELECT COUNT(*) FROM walk_sessions WHERE $PRO_RUNS")
    fun observeSessionCount(): Flow<Int>

    @Query("SELECT COUNT(*) AS runs, COALESCE(SUM(distanceMeters), 0) AS meters FROM walk_sessions WHERE $PRO_RUNS")
    fun observeRunTotals(): Flow<RunTotals>

    @Query("SELECT * FROM walk_sessions WHERE $PRO_RUNS AND uploadState = 'SIGNED' AND verdict NOT IN ('FLAGGED', 'VOID')")
    fun observeVerifiedSessions(): Flow<List<WalkSessionEntity>>

    @Query("SELECT COALESCE(SUM(durationSec), 0) FROM walk_sessions WHERE $PRO_RUNS AND startedAt >= :fromMillis")
    fun observeDurationSince(fromMillis: Long): Flow<Long>

    // ── 화면용: 지금 계정의 러닝만 ──
    // 다른 계정으로 다시 로그인하면 앞 계정의 러닝 · GPS 경로 · 누적 기록이 보이지 않게.

    @Query("SELECT * FROM walk_sessions WHERE $PRO_RUNS AND recordingOwner = :owner AND recordingOwner != 'legacy' ORDER BY startedAt DESC LIMIT :limit")
    fun observeRecentFor(owner: String, limit: Int): Flow<List<WalkSessionEntity>>

    @Query("SELECT COUNT(*) FROM walk_sessions WHERE $PRO_RUNS AND recordingOwner = :owner AND recordingOwner != 'legacy'")
    fun observeSessionCountFor(owner: String): Flow<Int>

    /** 지금 계정의 러닝 수 · 거리 — 서버가 무효로 본 러닝의 거리는 세지 않는다(리더보드 · 서버 합계와 같게, 2026-10-17 점검) */
    @Query("SELECT COUNT(*) AS runs, COALESCE(SUM(CASE WHEN verdict != 'VOID' THEN distanceMeters ELSE 0 END), 0) AS meters FROM walk_sessions WHERE $PRO_RUNS AND recordingOwner = :owner AND recordingOwner != 'legacy'")
    fun observeRunTotalsFor(owner: String): Flow<RunTotals>

    /**
     * 지금 계정의 러닝 걸음 합 — 업적의 누적 걸음(2026-12-09 테스터 "새 계정인데 거리 업적이 바로 열린다" — 예전에는 이 폰의 하루 걸음 전체를 셌다).
     * 무효 러닝은 세지 않는다(누적 거리와 같은 규칙)
     */
    @Query("SELECT COALESCE(SUM(CASE WHEN verdict != 'VOID' THEN steps ELSE 0 END), 0) FROM walk_sessions WHERE $PRO_RUNS AND recordingOwner = :owner AND recordingOwner != 'legacy'")
    fun observeRunStepsFor(owner: String): Flow<Long>

    /** 지금 계정의 가장 긴 러닝 거리(m) — 내 정보의 "최장 거리". 무효 러닝은 세지 않는다(누적 거리와 같은 규칙) */
    @Query("SELECT COALESCE(MAX(CASE WHEN verdict != 'VOID' THEN distanceMeters ELSE 0 END), 0) FROM walk_sessions WHERE $PRO_RUNS AND recordingOwner = :owner AND recordingOwner != 'legacy'")
    fun observeLongestMetersFor(owner: String): Flow<Double>

    /** 지금 계정의 가장 최근 러닝 — 내 정보의 "최근 러닝"(2026-10-26 시안). 없으면 null */
    @Query("SELECT * FROM walk_sessions WHERE $PRO_RUNS AND recordingOwner = :owner AND recordingOwner != 'legacy' ORDER BY startedAt DESC LIMIT 1")
    fun observeLatestFor(owner: String): Flow<WalkSessionEntity?>

    @Query("SELECT COALESCE(SUM(durationSec), 0) FROM walk_sessions WHERE $PRO_RUNS AND startedAt >= :fromMillis AND recordingOwner = :owner AND recordingOwner != 'legacy'")
    fun observeDurationSinceFor(owner: String, fromMillis: Long): Flow<Long>

    /** 지금 계정이 [fromMillis] 이후 시작한 러닝 수 · 거리 — 홈의 "이번 주" 요약. 무효 러닝은 빼고 센다. */
    @Query("SELECT COUNT(*) AS runs, COALESCE(SUM(distanceMeters), 0) AS meters FROM walk_sessions WHERE $PRO_RUNS AND startedAt >= :fromMillis AND recordingOwner = :owner AND recordingOwner != 'legacy' AND verdict != 'VOID'")
    fun observeRunTotalsSinceFor(owner: String, fromMillis: Long): Flow<RunTotals>

    /**
     * 아직 서버에 올리지 못한 세션을 오래된 것부터 준다.
     *
     * 오래된 순인 것은 `RewardDistributor` 의 청구 창이 7일이기 때문이다.
     * 최신 것부터 처리하면 창을 넘긴 세션이 영영 청구되지 않는다.
     * 다만 시도했다 실패한 세션은 시도한 때 순으로 뒤에 선다 — 오래된 러닝 둘이 계속 실패하면(연달아 둘이면 그 차례를
     * 멈춘다) 뒤의 러닝이 모두 기다리다 창을 넘겼다. 아직 시도하지 않은 세션은 시도한 때가 0 이라 오래된 순 그대로다.
     * 모임(크루 · 번개)에서 출발한 러닝(크루가 적혔거나 인원이 둘 이상)은 [GROUP_UPLOAD_HOLD_ATTEMPTS] 번 실패하기 전까지 맨 앞에,
     * 오래된 것부터 선다 — 다른 러닝이 먼저 올라가 그 방의 러닝 자리를 차지하지 않게.
     *
     * 경로가 없는 세션도 올린다 — 서버가 "경로 없는 러닝"의 하루 상한 안에서만 인정한다.
     * 거르면 그 러닝은 영영 "서버 확인 중"으로 남는다.
     * 걸음이 0 이어도 달린 시간이 있으면 올린다 — 신발은 켜 둔 시간만큼 닳는다(2026-10-19 사용자 결정, 서버 0068). 폰이 무효로 본
     * 러닝은 시간을 0 으로 적어(걸음도 0) 올리지 않는다. [ZERO_STEP_UPLOAD_FROM_MS] 전에 시작한 걸음 0 러닝은 예전처럼 올리지 않는다.
     */
    @Query(
        """
        SELECT * FROM walk_sessions
         WHERE $PRO_RUNS AND uploadState IN ('PENDING', 'FAILED')
           AND (steps > 0 OR (durationSec > 0 AND startedAt >= $ZERO_STEP_UPLOAD_FROM_MS))
           AND recordingOwner = :owner
         ORDER BY CASE WHEN (crewId <> '' OR partySize > 1) AND uploadAttempts < $GROUP_UPLOAD_HOLD_ATTEMPTS THEN 0 ELSE 1 END ASC,
                  CASE WHEN (crewId <> '' OR partySize > 1) AND uploadAttempts < $GROUP_UPLOAD_HOLD_ATTEMPTS THEN 0 ELSE uploadAttemptedAt END ASC,
                  startedAt ASC
         LIMIT :limit
        """,
    )
    suspend fun pendingUploads(limit: Int, owner: String = "legacy"): List<WalkSessionEntity>

    @Query("SELECT COUNT(*) FROM walk_sessions WHERE $PRO_RUNS AND uploadState IN ('PENDING', 'FAILED') AND (steps > 0 OR (durationSec > 0 AND startedAt >= $ZERO_STEP_UPLOAD_FROM_MS))")
    fun observePendingUploadCount(): Flow<Int>

    /**
     * 이 계정의 러닝 중 서버 확인을 기다리는 수 — 러닝 홈의 "확인 중".
     * 주인이 정해지기 전(legacy)의 러닝은 어느 계정으로도 올리지 않으므로 세지 않는다 — 영영 "확인 중"으로 남았다.
     */
    @Query(
        "SELECT COUNT(*) FROM walk_sessions WHERE $PRO_RUNS AND recordingOwner = :owner AND uploadState IN ('PENDING', 'FAILED') " +
            "AND (steps > 0 OR (durationSec > 0 AND startedAt >= $ZERO_STEP_UPLOAD_FROM_MS))",
    )
    fun observePendingUploadCountFor(owner: String): Flow<Int>

    /**
     * 크루 러닝으로 달린 거리를, 크루별로 묶어서.
     *
     * 크루 순위의 재료다. 크루 이름이 붙지 않은 세션(혼자·번개러닝)은
     * 빠진다 — 크루원이 혼자 달린 거리까지 세면 사람 많은 크루가 자동으로
     * 1등이 된다.
     *
     * @param fromMillis 이 시각 이후에 시작한 러닝만. 전체기간이면 0.
     */
    @Query(
        """
        SELECT crewId AS crewId,
               COALESCE(SUM(distanceMeters), 0) AS meters,
               COUNT(*) AS runs
          FROM walk_sessions
         WHERE $PRO_RUNS AND crewId != ''
           AND startedAt >= :fromMillis
         GROUP BY crewId
        """,
    )
    suspend fun crewDistances(fromMillis: Long): List<CrewDistance>

    @Update
    suspend fun update(session: WalkSessionEntity)

    // 계정을 구분하기 전의 기록은 기기 인증을 거친 별도의 읽기 전용 보관함에서만 조회한다.
    @Query("SELECT EXISTS(SELECT 1 FROM walk_sessions WHERE $PRO_RUNS AND recordingOwner = 'legacy')")
    fun hasArchivedRuns(): Flow<Boolean>

    @Query(
        "SELECT id, startedAt, durationSec, distanceMeters FROM walk_sessions " +
            "WHERE $PRO_RUNS AND recordingOwner = 'legacy' ORDER BY startedAt DESC, id DESC LIMIT :limit",
    )
    fun archivedRuns(limit: Int): Flow<List<ArchivedRun>>

    // ── 내 러닝 기록(2026-09-28) — 기간 목록 · 기간 전체 합계 · 막대 · 하나 · 삭제. 모두 지금 계정 ──

    /** 기간 안의 러닝 한 쪽 — 경로 글자는 빼고 가져온다(썸네일은 줄마다 따로). 최근 먼저 */
    @Query(
        """
        SELECT id, startedAt, endedAt, durationSec, distanceMeters, steps, uploadState, length(track) > 0 AS hasTrack, crewId, partySize
          FROM walk_sessions
         WHERE $PRO_RUNS AND recordingOwner = :owner AND recordingOwner != 'legacy' AND startedAt >= :from AND startedAt < :until
         ORDER BY startedAt DESC, id DESC
         LIMIT :limit
        """,
    )
    fun observeRecordRows(owner: String, from: Long, until: Long, limit: Int): Flow<List<RunRecordRow>>

    /**
     * 기간 전체의 합계 — 불러온 한 쪽이 아니라 기간 전체. 페이스는 거리와 시간이 모두 있는 러닝만의 시간 합 ÷ 거리 합.
     * [RecordTotals.measured] 는 거리가 있는 러닝 수 — 러닝은 있는데 0이면 거리를 모르는 것이지 0km 가 아니다.
     * 서버가 무효로 본 러닝의 거리 · 페이스는 세지 않는다(리더보드 · 서버 합계와 같게, 2026-10-17 점검).
     */
    @Query(
        """
        SELECT COUNT(*) AS runs,
               COALESCE(SUM(CASE WHEN distanceMeters > 0 AND verdict != 'VOID' THEN distanceMeters ELSE 0 END), 0) AS meters,
               COALESCE(SUM(durationSec), 0) AS seconds,
               COALESCE(SUM(CASE WHEN distanceMeters > 0 AND durationSec > 0 AND verdict != 'VOID' THEN distanceMeters ELSE 0 END), 0) AS pacedMeters,
               COALESCE(SUM(CASE WHEN distanceMeters > 0 AND durationSec > 0 AND verdict != 'VOID' THEN durationSec ELSE 0 END), 0) AS pacedSeconds,
               COALESCE(SUM(CASE WHEN distanceMeters > 0 AND verdict != 'VOID' THEN 1 ELSE 0 END), 0) AS measured
          FROM walk_sessions
         WHERE $PRO_RUNS AND recordingOwner = :owner AND recordingOwner != 'legacy' AND startedAt >= :from AND startedAt < :until
        """,
    )
    fun observeRecordTotals(owner: String, from: Long, until: Long): Flow<RecordTotals>

    /** 기간 안 러닝의 시작 시각 · 거리 — 주간 · 월간 막대 */
    @Query(
        "SELECT id, startedAt, CASE WHEN verdict != 'VOID' THEN distanceMeters ELSE 0 END AS meters FROM walk_sessions " +
            "WHERE $PRO_RUNS AND recordingOwner = :owner AND recordingOwner != 'legacy' AND startedAt >= :from AND startedAt < :until",
    )
    fun observeRunMarks(owner: String, from: Long, until: Long): Flow<List<com.stepup.android.domain.RunMark>>

    @Query("SELECT * FROM walk_sessions WHERE $PRO_RUNS AND id = :id AND recordingOwner = :owner AND recordingOwner != 'legacy'")
    fun observeRecord(owner: String, id: Long): Flow<WalkSessionEntity?>

    /** 가장 오래된 러닝의 시작 시각 — 기간 시트가 몇 년까지 거슬러 갈지. 없으면 null */
    @Query("SELECT MIN(startedAt) FROM walk_sessions WHERE $PRO_RUNS AND recordingOwner = :owner AND recordingOwner != 'legacy'")
    fun observeFirstRecordAt(owner: String): Flow<Long?>

    /**
     * 서버가 확인했지만 뒤 일(크루 표시 · 코스 기록)이 남은 이 계정의 러닝 — 오래된 것부터 [limit] 개(ClaimRepository.FOLLOW_UP_PENDING).
     * 최근 러닝 목록에서 거르지 않는다 — 뒤 일이 오래 막힌 동안 러닝이 많이 쌓이면 오래된 것이 목록 밖으로 밀려 영영 다시 나가지 않았다.
     */
    @Query(
        "SELECT * FROM walk_sessions WHERE $PRO_RUNS AND recordingOwner = :owner AND uploadState = 'SIGNED' AND uploadError = :marker " +
            "ORDER BY startedAt ASC LIMIT :limit",
    )
    suspend fun signedWithFollowUp(owner: String, marker: String, limit: Int): List<WalkSessionEntity>

    /** 러닝 이야기 — 지금 계정의 러닝 수. 서버가 0이어도 폰에 있으면 "처음"이라 하지 않는다 */
    @Query("SELECT COUNT(*) FROM walk_sessions WHERE $PRO_RUNS AND recordingOwner = :owner AND recordingOwner != 'legacy'")
    suspend fun countFor(owner: String): Int

    /** 러닝 이야기 — 서버 확인을 기다리는(아직 올리지 못한) 지금 계정의 러닝 중 [since] 뒤에 끝난 것 */
    @Query(
        "SELECT COUNT(*) FROM walk_sessions WHERE $PRO_RUNS AND recordingOwner = :owner AND uploadState IN ('PENDING', 'FAILED') " +
            "AND (steps > 0 OR (durationSec > 0 AND startedAt >= $ZERO_STEP_UPLOAD_FROM_MS)) AND endedAt >= :since",
    )
    suspend fun pendingSince(owner: String, since: Long): Int

    /** 시작 시각으로 기록 하나 찾기 — 방금 끝난 러닝 결과 · 지난 도전에서 그 기록을 연다 */
    @Query("SELECT id FROM walk_sessions WHERE $PRO_RUNS AND recordingOwner = :owner AND recordingOwner != 'legacy' AND startedAt = :startedAt ORDER BY id DESC LIMIT 1")
    suspend fun idForStart(owner: String, startedAt: Long): Long?

    /** 목록 썸네일용 경로 — 한 줄씩 필요할 때만 읽는다 */
    @Query("SELECT track FROM walk_sessions WHERE $PRO_RUNS AND id = :id AND recordingOwner = :owner AND recordingOwner != 'legacy'")
    suspend fun trackOf(owner: String, id: Long): String?

    /**
     * 이 휴대폰의 러닝 기록에서 하나를 지운다. 서버에 올려 보상을 확인받는 중인 러닝(PENDING · FAILED, 걸음이나 달린 시간 있음)은
     * 지우지 않는다 — 지우면 그 러닝의 확인이 영영 끝나지 않는다(걸음 0 러닝도 신발이 닳으므로 올라가야 한다). 지운 수를 돌려준다(0이면 지우지 않았다).
     * 주인이 정해지기 전의 러닝은 계정별 기록에서 지울 수 없다.
     */
    @Query(
        "DELETE FROM walk_sessions WHERE $PRO_RUNS AND id = :id AND recordingOwner = :owner AND recordingOwner != 'legacy' " +
            "AND NOT (recordingOwner = :owner AND uploadState IN ('PENDING', 'FAILED') AND (steps > 0 OR (durationSec > 0 AND startedAt >= $ZERO_STEP_UPLOAD_FROM_MS)))",
    )
    suspend fun deleteRecord(owner: String, id: Long): Int

    // ── AI 코칭(2026-10-16) — 지금 계정(account:…)의 기록만. 옛 기록(legacy) · 손님 기록은 코칭에 쓰지 않는다 ──

    /** 기간 안의 코칭 러닝 — 거리와 활성 시간이 모두 있는 것(무효 · 걸음 없는 기록은 빼고) */
    @Query(
        "SELECT id, startedAt, distanceMeters AS meters, durationSec AS seconds FROM walk_sessions " +
            "WHERE $PRO_RUNS AND recordingOwner = :owner AND startedAt >= :from AND startedAt < :until AND distanceMeters > 0 AND durationSec > 0 " +
            "AND verdict != 'VOID'",
    )
    fun observeCoachRuns(owner: String, from: Long, until: Long): Flow<List<com.stepup.android.domain.coaching.CoachRun>>

    /** 분석을 고를 수 있는 기록 — 최근 먼저(분석 탭의 기록 전환) */
    @Query(
        """
        SELECT id, startedAt, endedAt, durationSec, distanceMeters, steps, uploadState, length(track) > 0 AS hasTrack, crewId, partySize
          FROM walk_sessions
         WHERE $PRO_RUNS AND recordingOwner = :owner AND distanceMeters > 0 AND durationSec > 0
         ORDER BY startedAt DESC, id DESC
         LIMIT :limit
        """,
    )
    fun observeCoachRows(owner: String, limit: Int): Flow<List<RunRecordRow>>

    @Query("SELECT * FROM walk_sessions WHERE $PRO_RUNS AND id = :id AND recordingOwner = :owner")
    fun observeCoachRecord(owner: String, id: Long): Flow<WalkSessionEntity?>

    /** 자동 분석 — 서버가 확인했고 랩이 남은 최근 러닝 */
    @Query(
        "SELECT * FROM walk_sessions WHERE $PRO_RUNS AND recordingOwner = :owner AND uploadState = 'SIGNED' AND laps != '' " +
            "AND distanceMeters > 0 AND startedAt >= :since ORDER BY startedAt DESC LIMIT :limit",
    )
    suspend fun recentSignedWithLaps(owner: String, since: Long, limit: Int): List<WalkSessionEntity>
}

/** 기기 보관함 전용. 계정 정보와 위치를 포함하지 않는다. */
data class ArchivedRun(val id: Long, val startedAt: Long, val durationSec: Long, val distanceMeters: Double)

/** 기록 목록 한 줄 — [WalkSessionDao.observeRecordRows] */
data class RunRecordRow(
    val id: Long,
    val startedAt: Long,
    val endedAt: Long,
    val durationSec: Long,
    val distanceMeters: Double,
    val steps: Int,
    val uploadState: String,
    val hasTrack: Boolean,
    /** 크루 러닝이었다면 그 크루 — 혼자 · 번개는 빈 글자(내 기록의 보라 줄 · 배번) */
    val crewId: String = "",
    /** 함께 출발한 인원 — 2 이상이고 크루가 아니면 번개러닝 */
    val partySize: Int = 1,
)

/** 기간 전체 합계 — [WalkSessionDao.observeRecordTotals] */
data class RecordTotals(
    val runs: Int,
    val meters: Double,
    val seconds: Long,
    val pacedMeters: Double,
    val pacedSeconds: Long,
    val measured: Int,
)

/** [WalkSessionDao.crewDistances] 의 한 줄 — 크루 하나의 누적 거리(m)와 횟수 */
data class RunTotals(val runs: Int, val meters: Double)

data class RewardTypeTotals(val count: Int, val total: Double)

data class CrewDistance(
    val crewId: String,
    val meters: Double,
    val runs: Int,
)

data class RewardTotals(val balance: Double, val earned: Double, val spent: Double)

@Dao
interface RewardDao {

    /** 서버 원장으로 통째로 갈아 끼울 때 (EconomySync) */
    @Query("DELETE FROM rewards")
    suspend fun deleteAll()

    @Insert
    suspend fun insertAll(rows: List<RewardEntity>)

    /**
     * 잔고 · 번 것 · 쓴 것. 번 것은 러닝 · 목표 · 이벤트 · 파티 · 코스 보상만, 쓴 것은 뽑기 · 강화 ·
     * 부스터 · 수리 · 거래소 구매 · 수수료만 센다. 사기 주문을 걸었다 거두면(ESCROW) 같은 금액이
     * 번 것 · 쓴 것 양쪽에 붙고, 판매 대금 · 체인 넣기/꺼내기는 번 것 · 쓴 것이 아니다.
     */
    @Query(
        "SELECT COALESCE(SUM(amount), 0.0) AS balance, " +
            "COALESCE(SUM(CASE WHEN type IN ('EARN_WALK', 'BONUS_GOAL', 'EARN_EVENT', 'EARN_PARTY', 'EARN_COURSE', 'EARN_INVITE') AND amount > 0 THEN amount ELSE 0 END), 0.0) AS earned, " +
            "COALESCE(SUM(CASE WHEN type IN ('SPEND_MINT', 'SPEND_UPGRADE', 'SPEND_BOOST', 'SPEND_DRAW', 'SPEND_REPAIR', 'TRADE_BUY', 'TRADE_FEE') AND amount < 0 THEN -amount ELSE 0 END), 0.0) AS spent " +
            "FROM rewards",
    )
    fun observeTotals(): Flow<RewardTotals>

    @Insert
    suspend fun insert(reward: RewardEntity)

    @Query("SELECT COALESCE(SUM(amount), 0.0) FROM rewards")
    fun observeBalance(): Flow<Double>

    @Query("SELECT COALESCE(SUM(amount), 0.0) FROM rewards")
    suspend fun balanceNow(): Double

    /**
     * 잔액이 [entry] 의 차감액 이상일 때만 기록한다. 확인과 기록이 한 트랜잭션이라
     * 두 번 누르기처럼 동시에 들어온 차감이 둘 다 "잔액 충분"을 보고 통과하지 못한다.
     */
    @Transaction
    suspend fun spendIfEnough(entry: RewardEntity): Boolean {
        if (balanceNow() < -entry.amount) return false
        insert(entry)
        return true
    }

    @Query("SELECT * FROM rewards ORDER BY timestamp DESC, id DESC LIMIT :limit")
    fun observeLedger(limit: Int): Flow<List<RewardEntity>>

    /**
     * 지갑 이용 내역(지갑 v1) — 원장 **전체**에서 거른 뒤 한 쪽씩: [kind] 0 전체, 1 적립(양수), 2 사용(음수).
     * 같은 시각의 줄도 번호로 순서를 고정해 쪽을 늘려도 빠지거나 겹치지 않는다.
     */
    @Query(
        "SELECT * FROM rewards WHERE (:kind = 0 OR (:kind = 1 AND amount > 0) OR (:kind = 2 AND amount < 0)) " +
            "ORDER BY timestamp DESC, id DESC LIMIT :limit",
    )
    fun observeLedgerPage(kind: Int, limit: Int): Flow<List<RewardEntity>>

    @Query("SELECT COUNT(*) FROM rewards WHERE type = :type")
    fun observeCountByType(type: String): Flow<Int>

    /** 종류가 [types] 인 적립 줄(최신순) — 챌린지 기록 */
    @Query("SELECT * FROM rewards WHERE type IN (:types) AND amount > 0 ORDER BY timestamp DESC, id DESC LIMIT :limit")
    fun observeByTypes(types: List<String>, limit: Int): Flow<List<RewardEntity>>

    @Query("SELECT COUNT(*) FROM rewards WHERE type IN (:types)")
    fun observeCountByTypes(types: List<String>): Flow<Int>

    /** 종류가 [types] 인 적립 전체의 건수 · 합 — 목록은 잘라 보여도 요약은 전부로 */
    @Query("SELECT COUNT(*) AS count, COALESCE(SUM(amount), 0.0) AS total FROM rewards WHERE type IN (:types) AND amount > 0")
    fun observeTotalsByTypes(types: List<String>): Flow<RewardTypeTotals>

    /** 지금까지 번 SUP — [observeTotals] 의 earned 와 같은 종류만 */
    @Query("SELECT COALESCE(SUM(amount), 0.0) FROM rewards WHERE amount > 0 AND type IN ('EARN_WALK', 'BONUS_GOAL', 'EARN_EVENT', 'EARN_PARTY', 'EARN_COURSE', 'EARN_INVITE')")
    fun observeEarnedTotal(): Flow<Double>

    /**
     * [fromMillis] 이후 **번** SUP — 러닝 · 목표 보너스 · 이벤트 · 파티.
     *
     * 거래소에서 옮겨 온 줄(판매 대금, 에스크로 해제)은 넣지 않는다. 신발을
     * 판 돈이 "오늘 획득"에 섞이면 뛰지 않은 날도 많이 번 것처럼 보인다.
     */
    @Query(
        "SELECT COALESCE(SUM(amount), 0.0) FROM rewards " +
            "WHERE amount > 0 AND timestamp >= :fromMillis " +
            "AND type IN ('EARN_WALK', 'BONUS_GOAL', 'EARN_EVENT', 'EARN_PARTY', 'EARN_COURSE', 'EARN_INVITE')",
    )
    fun observeEarnedSince(fromMillis: Long): Flow<Double>

    /** [type] 한 종류가 [fromMillis] 이후 적힌 합 — 오늘 목표 보너스가 나갔는지 같은 것 */
    @Query("SELECT COALESCE(SUM(amount), 0.0) FROM rewards WHERE type = :type AND timestamp >= :fromMillis")
    fun observeSumOfTypeSince(type: String, fromMillis: Long): Flow<Double>
}

@Dao
interface SneakerDao {

    /** 서버 신발 목록으로 통째로 갈아 끼울 때 (EconomySync) */
    @Query("DELETE FROM sneakers")
    suspend fun deleteAll()

    @Insert
    suspend fun insertAll(rows: List<SneakerEntity>)

    @Insert
    suspend fun insert(sneaker: SneakerEntity): Long

    @Update
    suspend fun update(sneaker: SneakerEntity)

    @Delete
    suspend fun delete(sneaker: SneakerEntity)

    /**
     * rarity는 TEXT라 그냥 정렬하면 사전순(RARE > LEGENDARY > EPIC > COMMON)이 된다.
     * 도감은 등급이 높은 순으로 보여야 하므로 정렬 키를 따로 만든다.
     */
    @Query(
        """
        SELECT * FROM sneakers
        ORDER BY equipped DESC,
            CASE rarity
                WHEN 'LEGENDARY' THEN 3
                WHEN 'EPIC' THEN 2
                WHEN 'RARE' THEN 1
                ELSE 0
            END DESC,
            acquiredAt DESC
        """
    )
    fun observeAll(): Flow<List<SneakerEntity>>

    @Query("SELECT * FROM sneakers WHERE equipped = 1 LIMIT 1")
    fun observeEquipped(): Flow<SneakerEntity?>

    @Query("SELECT * FROM sneakers WHERE equipped = 1 LIMIT 1")
    suspend fun equippedNow(): SneakerEntity?

    @Query("SELECT * FROM sneakers WHERE id = :id")
    suspend fun byId(id: Long): SneakerEntity?

    /**
     * 강화 경험치 통만 바꾼다(서버 0118 — my_shoe_xp · forge_xp_add 의 xp_after · need_after). 만렙이면 [need] 는 null.
     * 서버 번호로 찾는다(서버 신발은 폰 번호 = 서버 번호지만, 거래소로 온 옛 줄은 다를 수 있다). 바뀐 줄 수를 돌려준다
     */
    @Query("UPDATE sneakers SET forgeXp = :xp, forgeNeed = :need WHERE serverId = :serverId")
    suspend fun setForgeXp(serverId: Long, xp: Int?, need: Int?): Int

    @Query("UPDATE sneakers SET equipped = 0")
    suspend fun clearEquipped()

    /** One atomic write; a stale/missing target must not clear the current equipment. */
    @Query("UPDATE sneakers SET equipped = CASE WHEN id = :id THEN 1 ELSE 0 END WHERE EXISTS (SELECT 1 FROM sneakers WHERE id = :id)")
    suspend fun equipExclusively(id: Long): Int

    @Query("SELECT COUNT(*) FROM sneakers")
    suspend fun count(): Int

    @Query("SELECT COUNT(*) FROM sneakers")
    fun observeCount(): Flow<Int>

    @Query("SELECT COALESCE(MAX(mintNumber), 0) FROM sneakers")
    suspend fun maxMintNumber(): Int

    // ── 거래소와 맞춰 보기 ──────────────────────────────────────

    @Query("SELECT * FROM sneakers")
    suspend fun allNow(): List<SneakerEntity>

    @Query("SELECT * FROM sneakers WHERE serverId = :serverId LIMIT 1")
    suspend fun byServerId(serverId: Long): SneakerEntity?

    @Query("UPDATE sneakers SET serverId = :serverId WHERE id = :id")
    suspend fun setServerId(id: Long, serverId: Long)

    /** 거래소가 아는 신발들. 팔렸는지 맞춰 보는 데 쓴다. */
    @Query("SELECT * FROM sneakers WHERE serverId <> 0")
    suspend fun registered(): List<SneakerEntity>
}

@Dao
interface NewsDao {

    // 기본값을 두지 않는다 — Room 의 @Query 는 코틀린 기본 인자와 잘 맞지 않는다.
    @Query("SELECT * FROM news_items WHERE kind = :kind ORDER BY publishedAt DESC LIMIT :limit")
    fun observe(kind: String, limit: Int): Flow<List<NewsItemEntity>>

    @Insert(onConflict = OnConflictStrategy.REPLACE)
    suspend fun upsert(items: List<NewsItemEntity>)

    /** 받아 온 것으로 갈아 끼운다. 지운 글이 계속 남아 있지 않게. */
    @Query("DELETE FROM news_items WHERE kind = :kind")
    suspend fun clear(kind: String)

    @Transaction
    suspend fun replace(kind: String, items: List<NewsItemEntity>) {
        clear(kind)
        upsert(items)
    }
}

@Dao
interface BoostDao {

    /** 서버 부스터 목록으로 통째로 갈아 끼울 때 (EconomySync) */
    @Query("DELETE FROM boosts")
    suspend fun deleteAll()

    @Insert
    suspend fun insertAll(rows: List<BoostEntity>)

    @Insert
    suspend fun insert(boost: BoostEntity)

    @Query("SELECT * FROM boosts WHERE expiresAt > :now ORDER BY expiresAt ASC")
    fun observeActive(now: Long): Flow<List<BoostEntity>>

    @Query("SELECT * FROM boosts WHERE type = :type AND expiresAt > :now LIMIT 1")
    suspend fun activeOf(type: String, now: Long): BoostEntity?

    /** [at] 에 켜져 있던 부스트 — 서버(economy.boost_active)처럼 산 뒤 · 끝나기 전. 러닝의 부스터는 시작 시각으로 본다 */
    @Query("SELECT * FROM boosts WHERE type = :type AND activatedAt <= :at AND expiresAt > :at LIMIT 1")
    suspend fun activeAt(type: String, at: Long): BoostEntity?

    /** [from]~[to] 사이에 한 번이라도 켜져 있던 [type] 부스트 */
    @Query("SELECT * FROM boosts WHERE type = :type AND activatedAt < :to AND expiresAt > :from LIMIT 1")
    suspend fun activeDuring(type: String, from: Long, to: Long): BoostEntity?

    @Query("DELETE FROM boosts WHERE expiresAt <= :now")
    suspend fun purgeExpired(now: Long)
}

@Dao
interface ClaimedEventDao {

    // 이미 받은 기록이 있으면 그대로 둔다(같은 키로 다시 넣다 충돌해 죽지 않게).
    @Insert(onConflict = OnConflictStrategy.IGNORE)
    suspend fun insert(entity: ClaimedEventEntity)

    @Query("SELECT * FROM claimed_events")
    fun observeAll(): Flow<List<ClaimedEventEntity>>

    @Query("SELECT * FROM claimed_events WHERE eventId = :id")
    suspend fun byId(id: String): ClaimedEventEntity?

    /** 계정을 지웠을 때 — 이 폰의 다음 계정이 이미 받은 것으로 막히지 않게 */
    @Query("DELETE FROM claimed_events")
    suspend fun deleteAll()

    @Insert
    suspend fun insertReward(reward: RewardEntity)

    @Insert
    suspend fun insertNotification(notification: NotificationEntity)

    /** The receipt, local credit and notification commit together, or none of them do. */
    @Transaction
    suspend fun recordPaidClaim(claim: ClaimedEventEntity, eventId: String): Boolean {
        require(claim.amount.isFinite() && claim.amount > 0)
        if (byId(claim.eventId) != null) return false
        insert(claim)
        insertReward(RewardEntity(timestamp = claim.claimedAt, type = RewardType.EARN_EVENT,
            amount = claim.amount, description = "이벤트 보상: $eventId"))
        insertNotification(NotificationEntity(timestamp = claim.claimedAt,
            type = NotificationType.EVENT_CLAIMED, argText = eventId, argAmount = claim.amount,
            argExtra = "", read = false, actioned = false))
        return true
    }
}

@Dao
interface CrewDao {

    @Insert
    suspend fun insert(entity: CrewMembershipEntity)

    @Query("SELECT * FROM crew_memberships")
    fun observeAll(): Flow<List<CrewMembershipEntity>>

    @Query("DELETE FROM crew_memberships WHERE crewId = :id")
    suspend fun leave(id: String)

    /** 크루가 서버로 옮겨 가면서 폰 안의 가입 기록은 더 쓰지 않는다 */
    @Query("DELETE FROM crew_memberships")
    suspend fun clear()
}

@Dao
interface CrewInfoDao {

    @Upsert
    suspend fun upsert(entity: CrewEntity)

    @Upsert
    suspend fun upsertAll(entities: List<CrewEntity>)

    @Query("SELECT * FROM crews ORDER BY kmAway ASC")
    fun observeAll(): Flow<List<CrewEntity>>

    @Query("SELECT * FROM crews WHERE id = :id")
    suspend fun byId(id: String): CrewEntity?

    @Query("SELECT COUNT(*) FROM crews")
    suspend fun count(): Int

    /** 크루가 서버로 옮겨 가면서 폰 안의 크루(시드 포함)는 더 쓰지 않는다 */
    @Query("DELETE FROM crews")
    suspend fun clear()
}

@Dao
interface PostDao {

    @Insert
    suspend fun insert(entity: PostEntity): Long

    @Insert
    suspend fun insertAll(entities: List<PostEntity>): List<Long>

    @Update
    suspend fun update(entity: PostEntity)

    @Query("DELETE FROM posts WHERE id = :id")
    suspend fun delete(id: Long)

    @Query("SELECT * FROM posts ORDER BY createdAt DESC")
    fun observeAll(): Flow<List<PostEntity>>

    /** 핫글을 뽑을 때처럼 한 번만 훑으면 되는 경우 */
    @Query("SELECT * FROM posts ORDER BY createdAt DESC")
    suspend fun allOnce(): List<PostEntity>

    @Query("SELECT * FROM posts WHERE id = :id")
    suspend fun byId(id: Long): PostEntity?

    @Query("SELECT COUNT(*) FROM posts")
    suspend fun count(): Int

    @Query("SELECT COUNT(*) FROM posts WHERE mine = 1")
    fun observeMineCount(): Flow<Int>

    /** 게시판이 서버로 옮겨 가면서 폰 안의 글(데모 포함)은 더 쓰지 않는다 */
    @Query("DELETE FROM posts")
    suspend fun clear()
}

@Dao
interface CourseDao {

    @Insert
    suspend fun insert(entity: CourseEntity): Long

    @Insert
    suspend fun insertAll(entities: List<CourseEntity>)

    @Update
    suspend fun update(entity: CourseEntity)

    /** 내 코스나 게시판에서 받아 둔 코스만 지운다. 기본 공원 코스는 남는다. */
    @Query("DELETE FROM courses WHERE id = :id AND (mine = 1 OR shared = 0)")
    suspend fun deleteLocal(id: Long)

    /** 같은 길의 코스 — 게시판 코스를 두 번 받아 두지 않게 찾는다. */
    @Query("SELECT * FROM courses WHERE track = :track ORDER BY mine DESC LIMIT 1")
    suspend fun byTrack(track: String): CourseEntity?

    /**
     * 데모 코스만 지운다. 내가 만든 코스는 남는다.
     *
     * 데모 코스의 좌표가 바뀔 때 갈아 끼우는 데 쓴다 — 예전 것은 지도 위에서
     * 한강을 가로질렀고, 그대로 두면 이미 설치한 사람은 계속 그 선을 본다.
     */
    @Query("DELETE FROM courses WHERE mine = 0 AND shared = 1")
    suspend fun deleteSeeded()

    @Query("SELECT * FROM courses ORDER BY mine DESC, createdAt DESC")
    fun observeAll(): Flow<List<CourseEntity>>

    @Query("SELECT * FROM courses WHERE id = :id")
    suspend fun byId(id: Long): CourseEntity?

    @Query("SELECT COUNT(*) FROM courses")
    suspend fun count(): Int
}

@Dao
interface CommentDao {

    @Insert
    suspend fun insert(entity: CommentEntity): Long

    @Insert
    suspend fun insertAll(entities: List<CommentEntity>)

    @Query("DELETE FROM comments WHERE id = :id OR parentId = :id")
    suspend fun deleteWithReplies(id: Long)

    @Query("DELETE FROM comments WHERE postId = :postId")
    suspend fun deleteForPost(postId: Long)

    @Query("SELECT * FROM comments WHERE postId = :postId ORDER BY createdAt ASC")
    fun observeForPost(postId: Long): Flow<List<CommentEntity>>

    @Query("SELECT * FROM comments WHERE id = :id")
    suspend fun byId(id: Long): CommentEntity?

    @Query("SELECT COUNT(*) FROM comments WHERE postId = :postId")
    suspend fun countForPost(postId: Long): Int

    @Query("SELECT COUNT(*) FROM comments WHERE parentId = :commentId")
    suspend fun replyCount(commentId: Long): Int

    @Query(
        "SELECT * FROM comments WHERE postId = :postId AND parentId = 0 AND mine = 1 " +
            "ORDER BY createdAt DESC LIMIT 1"
    )
    suspend fun latestMineTopLevel(postId: Long): CommentEntity?

    @Query("SELECT COUNT(*) FROM comments")
    suspend fun count(): Int

    /** 게시판이 서버로 옮겨 가면서 폰 안의 댓글(데모 포함)은 더 쓰지 않는다 */
    @Query("DELETE FROM comments")
    suspend fun clear()
}

@Dao
interface NotificationDao {

    @Insert
    suspend fun insert(entity: NotificationEntity)

    @Query("SELECT * FROM notifications ORDER BY timestamp DESC LIMIT :limit")
    fun observeAll(limit: Int): Flow<List<NotificationEntity>>

    @Query("SELECT COUNT(*) FROM notifications WHERE read = 0")
    fun observeUnreadCount(): Flow<Int>

    @Query("UPDATE notifications SET read = 1")
    suspend fun markAllRead()

    /** 알림 하나를 열어 봤다 — 읽음만 바꾼다(처리 여부 · 행은 그대로) */
    @Query("UPDATE notifications SET read = 1 WHERE id = :id")
    suspend fun markRead(id: Long): Int

    /**
     * "모두 읽음" — 누른 때 화면에 있던 알림까지(:upToId 이하)만 읽음으로 바꾼다.
     * 그 뒤에 들어온 알림은 새 알림으로 남는다. 처리 여부 · 행은 그대로.
     */
    @Query("UPDATE notifications SET read = 1 WHERE read = 0 AND id <= :upToId")
    suspend fun markReadUpTo(upToId: Long): Int

    /** 가장 최근에 들어온 알림 번호 — 목록 한도(100) 밖의 알림까지 센다 */
    @Query("SELECT MAX(id) FROM notifications")
    fun observeNewestId(): Flow<Long?>

    @Query("SELECT * FROM notifications WHERE id = :id")
    suspend fun byId(id: Long): NotificationEntity?

    @Query("UPDATE notifications SET actioned = 1, read = 1 WHERE id = :id")
    suspend fun markActioned(id: Long)

    @Query("DELETE FROM notifications WHERE id = :id")
    suspend fun delete(id: Long)

    @Query("SELECT COUNT(*) FROM notifications")
    suspend fun count(): Int

    @Query("DELETE FROM notifications")
    suspend fun clear()

    /** 예전 첫 실행 때 넣어 둔, 이제는 없는 크루로 가는 초대 알림 */
    @Query(
        "DELETE FROM notifications WHERE type IN ('CREW_INVITE', 'PARTY_INVITE') " +
            "AND argExtra IN (:crewIds)",
    )
    suspend fun deleteInvitesTo(crewIds: List<String>)

    @Query("DELETE FROM notifications WHERE type = :type")
    suspend fun deleteByType(type: String)

    /**
     * 알림 기록 지우기(설정) — 아직 처리하지 않은 액션형 알림(초대·미수령 보상)은 남긴다.
     * 나머지는 전부 지운다. 알림함의 "모두 읽음"(markReadUpTo)은 행을 지우지 않는다.
     */
    @Query(
        """
        DELETE FROM notifications
        WHERE actioned = 1
           OR type NOT IN ('CREW_INVITE', 'PARTY_INVITE', 'EVENT_REWARD')
        """
    )
    suspend fun clearExceptPendingActions()
}
