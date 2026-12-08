package com.stepup.android.data.local

import androidx.room.Dao
import androidx.room.Query
import androidx.room.Update
import kotlinx.coroutines.flow.Flow

/** 라이트 러닝만 — [LiteRunDao] 의 모든 질의가 이 조건으로 시작한다(프로 줄은 [PRO_RUNS] 로 [WalkSessionDao] 만 읽는다) */
const val LITE_RUNS = "edition = 'LITE'"

/**
 * 라이트 러닝(2026-12-01) — 프로와 같은 walk_sessions 표에 적되 edition = 'LITE' 줄만 읽고 쓴다. 러닝을 적는 것은 정산
 * 영수증과 함께 한 번만 적는 [com.stepup.android.data.repo.RunSettlementRepository] 가 맡고(같은 러닝이 두 번 적히지 않게), 여기는
 * 라이트 올리기(lite_record_run) · 라이트 결과 화면이 읽는 길이다. 라이트의 지난 기록 목록은 서버(lite_runs)가 정본이다.
 */
@Dao
interface LiteRunDao {

    /**
     * 아직 올리지 못한 이 계정의 라이트 러닝 — 시도한 때 · 시작한 때 순(실패한 러닝은 뒤에 선다). 걸음이나 달린 시간이 있는 것만 —
     * 폰이 무효로 본 러닝(가짜 위치 · 걸음 흉내)은 처음부터 REJECTED 로 적어 여기 오지 않는다.
     */
    @Query(
        """
        SELECT * FROM walk_sessions
         WHERE $LITE_RUNS AND recordingOwner = :owner AND uploadState IN ('PENDING', 'FAILED')
           AND (steps > 0 OR durationSec > 0)
         ORDER BY uploadAttemptedAt ASC, startedAt ASC
         LIMIT :limit
        """,
    )
    suspend fun pendingUploads(owner: String, limit: Int): List<WalkSessionEntity>

    @Update
    suspend fun update(session: WalkSessionEntity)

    /** 방금 끝난 라이트 러닝 하나(시작 시각으로) — 결과 화면이 "확인 중" → 받은 포인트를 본다 */
    @Query("SELECT * FROM walk_sessions WHERE $LITE_RUNS AND recordingOwner = :owner AND startedAt = :startedAt ORDER BY id DESC LIMIT 1")
    fun observeRun(owner: String, startedAt: Long): Flow<WalkSessionEntity?>

    /** 서버 러닝 번호(lite_record_run 의 run_id — claimSessionHash 에 적는다)로 이 폰의 라이트 러닝 줄 하나 */
    @Query("SELECT * FROM walk_sessions WHERE $LITE_RUNS AND claimSessionHash = :runId ORDER BY id DESC LIMIT 1")
    suspend fun byServerRun(runId: String): WalkSessionEntity?

    /** 이 계정에서 아직 서버가 확인하지 않은 라이트 러닝 — 라이트 내 기록이 "확인 중"으로 앞에 붙일 수 있다(최근 먼저) */
    @Query(
        "SELECT * FROM walk_sessions WHERE $LITE_RUNS AND recordingOwner = :owner AND uploadState IN ('PENDING', 'FAILED') " +
            "AND (steps > 0 OR durationSec > 0) ORDER BY startedAt DESC",
    )
    fun observePending(owner: String): Flow<List<WalkSessionEntity>>

    /**
     * 이 계정의 라이트 러닝 줄을 모두 지운다 — 라이트 계정만 지웠을 때(lite_account_delete). 올리지 못한 줄도 — 지운 계정의 러닝이
     * 다음에 만드는 새 라이트 계정으로 올라가지 않게. 프로 줄([PRO_RUNS])은 건드리지 않는다
     */
    @Query("DELETE FROM walk_sessions WHERE $LITE_RUNS AND recordingOwner = :owner")
    suspend fun deleteFor(owner: String): Int
}
