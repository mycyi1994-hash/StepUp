package com.stepup.android.data.repo

import com.stepup.android.data.local.LiteRunDao
import com.stepup.android.data.local.UploadState
import com.stepup.android.data.local.WalkSessionEntity
import com.stepup.android.data.remote.LiteFlashOpened
import com.stepup.android.data.remote.LiteFlashRow
import com.stepup.android.data.remote.LiteRunApi
import com.stepup.android.data.remote.LiteRunRecorded
import com.stepup.android.data.remote.LiteRunRecorder
import com.stepup.android.data.remote.ServerResult
import com.stepup.android.data.remote.jsonBody
import com.stepup.android.data.remote.toIsoInstant
import com.stepup.android.domain.LiteRunLocal
import com.stepup.android.domain.RecordingOwner
import com.stepup.android.domain.RunEdition
import java.util.concurrent.ConcurrentHashMap
import kotlinx.coroutines.channels.BufferOverflow
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

/**
 * 라이트 러닝 올리기(2026-12-01) — 폰 DB 의 edition = 'LITE' 줄만 lite_record_run 으로 보낸다. 프로 올리기([ClaimRepository] · record_session)와
 * 따로 돈다: 프로의 뒤 일(목표 보너스 · 잔고 맞추기 · 오늘의 보상 · 크루 표시 · 코스 기록 · 아이템 묶기 · 과속 신고 · AI 코칭)을 하나도 하지 않는다.
 *
 * 포인트는 서버가 정한 값만 적는다(폰은 셈하지 않는다). 서버가 아직 함수를 모르거나 라이트를 꺼 두었으면 거절로 굳히지 않고 기다린다
 * ([LiteRunApi.softenMissing]) — 그 러닝은 결과 화면에 "확인 중"으로 남았다가 함수가 생기면 올라간다.
 */
class LiteRunUploads(
    private val dao: LiteRunDao,
    private val recorder: LiteRunRecorder,
    private val owner: suspend () -> String,
    private val now: () -> Long = System::currentTimeMillis,
) {
    private val lock = Mutex()

    /** 이번 실행에서 서버가 확인한 라이트 러닝의 답(시작 시각 → 답) — 결과 화면의 레벨업 · 오늘 최대 줄. 앱을 다시 켜면 비어 있다 */
    private val _recorded = MutableStateFlow<Map<Long, LiteRunRecorded>>(emptyMap())
    val recorded: StateFlow<Map<Long, LiteRunRecorded>> = _recorded.asStateFlow()

    /**
     * 라이트 러닝을 서버가 하나라도 확인했다 — 라이트 메인 · 내 정보가 lite_me 를 다시 읽을 신호(포인트 · 신발 레벨이 바뀌었다).
     * 지난 값은 남기지 않는다(나중에 모은 화면이 옛 신호로 다시 읽지 않게).
     */
    private val _changed = MutableSharedFlow<Unit>(extraBufferCapacity = 1, onBufferOverflow = BufferOverflow.DROP_OLDEST)
    val changed: SharedFlow<Unit> = _changed

    /** 방금 끝난 라이트 러닝 하나 — 시작 시각으로(결과 화면) */
    fun run(recordingOwner: String, startedAt: Long): Flow<WalkSessionEntity?> = dao.observeRun(recordingOwner, startedAt)

    /** 아직 서버가 확인하지 않은 이 계정의 라이트 러닝 */
    @OptIn(kotlinx.coroutines.ExperimentalCoroutinesApi::class)
    fun pending(owner: Flow<String>): Flow<List<WalkSessionEntity>> = owner.flatMapLatest { dao.observePending(it) }

    /**
     * 대기열을 한 번 훑는다 — 한 번에 [limit] 개. 결말은 프로 올리기와 같은 모양([UploadRun]) — 일꾼이 다시 깨울지 정한다.
     * 로그인한 계정의 러닝만(손님 · 옛 기록은 라이트가 아니다). 다른 계정으로 바뀐 동안의 러닝은 그 계정으로 다시 로그인하면 올린다.
     */
    suspend fun uploadPending(limit: Int = 10): UploadRun = lock.withLock {
        if (!recorder.isConfigured) return UploadRun(blockedBy = "lite: not configured")
        val who = owner()
        val userId = RecordingOwner.userId(who) ?: return UploadRun()
        val pending = dao.pendingUploads(who, limit)
        var signed = 0
        var rejected = 0
        var failed = 0
        var retriesInRow = 0
        for (row in pending) {
            if (RunEdition.of(row.edition) != RunEdition.LITE) continue
            when (val result = recorder.recordRun(body(row), userId)) {
                is ServerResult.Ok -> {
                    val answer = result.value
                    dao.update(
                        row.copy(
                            uploadState = UploadState.SIGNED.name,
                            uploadAttemptedAt = now(),
                            uploadAttempts = row.uploadAttempts + 1,
                            uploadError = "",
                            verdict = answer.verdict,
                            verdictReason = answer.reason,
                            // 서버가 정한 포인트(P) — 프로의 SUP 칸(claimAmount)은 쓰지 않는다
                            pointsEarned = answer.points.toDouble(),
                            claimSessionHash = answer.runId,
                        ),
                    )
                    _recorded.update { it + (row.startedAt to answer) }
                    signed++
                    retriesInRow = 0
                }
                is ServerResult.Rejected -> {
                    dao.update(
                        row.copy(
                            uploadState = UploadState.REJECTED.name,
                            uploadAttemptedAt = now(),
                            uploadAttempts = row.uploadAttempts + 1,
                            uploadError = result.reason,
                            verdict = LiteRunRecorded.VERDICT_VOID,
                        ),
                    )
                    rejected++
                    retriesInRow = 0
                }
                is ServerResult.Retry -> {
                    dao.update(
                        row.copy(
                            uploadState = UploadState.FAILED.name,
                            uploadAttemptedAt = now(),
                            uploadAttempts = row.uploadAttempts + 1,
                            uploadError = result.reason,
                        ),
                    )
                    failed++
                    // 연달아 두 번 끊기면 서버나 연결이 멈춘 것이다 — 남은 러닝은 다음 차례에(프로 올리기와 같은 규칙)
                    if (++retriesInRow >= 2) break
                }
                is ServerResult.SignInRequired -> {
                    if (signed > 0) _changed.tryEmit(Unit)
                    return UploadRun(signed = signed, rejected = rejected, failed = failed, blockedBy = result.reason)
                }
            }
        }
        if (signed > 0) _changed.tryEmit(Unit)
        UploadRun(signed = signed, rejected = rejected, failed = failed, shouldRetry = failed > 0)
    }

    /**
     * 광고 · 플러스로 더 받은 뒤 다시 읽은 러닝([run]) — 결과 화면의 대답(포인트 · 남은 버튼)과 폰 DB 의 포인트를 서버 값으로 고친다.
     * 이 실행에서 확인한 러닝이 아니면 DB 만.
     */
    suspend fun settle(run: com.stepup.android.domain.lite.LiteRun) {
        _recorded.update { map ->
            map.mapValues { (_, answer) -> if (answer.runId == run.id) answer.settledBy(run) else answer }
        }
        dao.byServerRun(run.id)?.let { row ->
            if (row.pointsEarned != run.points.toDouble()) dao.update(row.copy(pointsEarned = run.points.toDouble()))
        }
    }

    companion object {
        /**
         * lite_record_run 의 p — {client_id, started_at, ended_at, active_sec, steps, distance_m, route?, flash_post_id?}(서버 0135).
         * client_id 는 계정 · 시작 시각으로 늘 같다 — 답을 잃고 다시 보내도 서버가 한 번만 센다.
         */
        fun body(row: WalkSessionEntity): String = jsonBody {
            put("client_id", LiteRunLocal.clientId(row.recordingOwner, row.startedAt))
            put("started_at", row.startedAt.toIsoInstant())
            put("ended_at", maxOf(row.endedAt, row.startedAt).toIsoInstant())
            put("active_sec", row.durationSec.coerceAtLeast(0))
            put("steps", row.steps.coerceAtLeast(0))
            put("distance_m", row.distanceMeters.takeIf { it.isFinite() && it >= 0 } ?: 0.0)
            if (row.track.isNotBlank()) put("route", row.track)
            if (row.flashPostId > 0) put("flash_post_id", row.flashPostId)
        }
    }
}

/** 라이트 번개 목록의 상태 */
sealed interface LiteFlashList {
    data object Loading : LiteFlashList

    data class Ready(val rooms: List<LiteFlashRow>, val serverOffsetMs: Long = 0) : LiteFlashList {
        /** 지금 모여 있는 사람 — 열린 방마다 참가한 사람의 합(메인 카드 "지금 N명이 모여 있어요") */
        val gathered: Int get() = rooms.sumOf { it.joinedCount.coerceAtLeast(0) }
    }

    /** 서버에 라이트 번개가 아직 없거나 꺼져 있다 — "지금은 열 수 없어요" */
    data object Unavailable : LiteFlashList

    data object SignIn : LiteFlashList

    /** 연결이 끊겼다 — 다시 */
    data object Failed : LiteFlashList
}

/** 라이트 번개를 열거나 들어간 결과 */
sealed interface LiteFlashEnter {
    data class Ok(val postId: Long) : LiteFlashEnter
    data object Unavailable : LiteFlashEnter
    data object SignIn : LiteFlashEnter
    /** 서버가 받지 않았다(정원 · 지난 모임 · 라이트 계정이 아님) — 까닭은 서버 글 */
    data class Refused(val reason: String) : LiteFlashEnter
    data object Failed : LiteFlashEnter
}

/**
 * 라이트 번개러닝(2026-12-01) — 목록(lite_flash_list) · 열기(lite_flash_open) · 참가(join_flash). 대기실 · 출발은 프로와 같은 방(party_* —
 * [CrewRepository.openFlashLobby])을 그대로 쓴다. 라이트 번개는 라이트끼리 — 서버가 프로 목록 · 피드에서 가린다.
 */
class LiteFlashRepository(private val api: LiteRunApi) {
    private val _list = MutableStateFlow<LiteFlashList>(LiteFlashList.Loading)
    val list: StateFlow<LiteFlashList> = _list.asStateFlow()

    suspend fun refresh() {
        _list.value = when (val result = api.flashList()) {
            is ServerResult.Ok -> LiteFlashList.Ready(result.value)
            is ServerResult.Rejected -> if (LiteRunApi.unavailable(result.reason)) LiteFlashList.Unavailable else LiteFlashList.Failed
            is ServerResult.Retry -> if (LiteRunApi.unavailable(result.reason)) LiteFlashList.Unavailable
            else (_list.value as? LiteFlashList.Ready) ?: LiteFlashList.Failed
            is ServerResult.SignInRequired -> LiteFlashList.SignIn
        }
    }

    /** 새 라이트 번개를 연다 — 같은 [request] 면(답을 잃고 다시 누름) 같은 글 · 방. 연 사람은 첫 참가자다 */
    suspend fun open(request: String, leadMinutes: Int, title: String? = null): LiteFlashEnter =
        enterOf(api.openFlash(request, leadMinutes, title)) { it.postId }.also { if (it is LiteFlashEnter.Ok) LiteFlashRooms.markJoined(it.postId) }

    /** 열린 라이트 번개에 참가한다 — 이미 참가했으면 그대로 */
    suspend fun join(postId: Long): LiteFlashEnter =
        enterOf(api.joinFlash(postId)) { postId }.also { if (it is LiteFlashEnter.Ok) LiteFlashRooms.markJoined(postId) }

    /** 대기실을 나오며 참가를 거둔다 — 실패해도 그만(대기실은 이미 나왔다) */
    suspend fun leave(postId: Long) {
        LiteFlashRooms.forgetJoined(postId)
        runCatching { api.leaveFlash(postId) }
    }

    private fun <T> enterOf(result: ServerResult<T>, postId: (T) -> Long): LiteFlashEnter = when (result) {
        is ServerResult.Ok -> LiteFlashEnter.Ok(postId(result.value))
        is ServerResult.Rejected ->
            if (LiteRunApi.unavailable(result.reason)) LiteFlashEnter.Unavailable else LiteFlashEnter.Refused(result.reason)
        is ServerResult.Retry -> if (LiteRunApi.unavailable(result.reason)) LiteFlashEnter.Unavailable else LiteFlashEnter.Failed
        is ServerResult.SignInRequired -> LiteFlashEnter.SignIn
    }
}

/**
 * 이 폰이 라이트에서 연 · 들어간 번개 글 — 프로의 모임 출발(PartyRunStartHost)이 라이트 방의 러닝을 프로로 켜지 않게 본다.
 * 라이트 대기실은 라이트 화면이 스스로 러닝을 켠다(edition = LITE · flash_post_id). 앱이 살아 있는 동안만.
 */
object LiteFlashRooms {
    private val posts: MutableSet<Long> = ConcurrentHashMap.newKeySet()
    private val joinedPosts: MutableSet<Long> = ConcurrentHashMap.newKeySet()

    fun mark(postId: Long) {
        if (postId > 0) posts.add(postId)
    }

    fun owns(postId: Long?): Boolean = postId != null && postId in posts

    /** 이 폰이 참가한(연) 라이트 번개 — 대기실이 join_flash 를 다시 보내지 않게(모이는 시각이 지난 뒤에는 서버가 참가를 받지 않는다) */
    fun markJoined(postId: Long) {
        mark(postId)
        if (postId > 0) joinedPosts.add(postId)
    }

    fun joined(postId: Long): Boolean = postId in joinedPosts

    fun forgetJoined(postId: Long) {
        joinedPosts.remove(postId)
    }
}

/** 라이트 러닝 · 번개의 하나뿐인 자리 — ServiceLocator 가 이미 만든 서버 · DB 를 쓴다(앱 A 의 LiteRepository 와 따로) */
object LiteRuns {
    @Volatile private var uploadsOverride: LiteRunUploads? = null
    @Volatile private var flashOverride: LiteFlashRepository? = null

    private val api: LiteRunApi by lazy { LiteRunApi(com.stepup.android.core.ServiceLocator.server) }

    private val defaultUploads: LiteRunUploads by lazy {
        LiteRunUploads(
            dao = com.stepup.android.core.ServiceLocator.database.liteRunDao(),
            recorder = api,
            owner = { com.stepup.android.core.ServiceLocator.sessionHolder.recordingOwner() },
        )
    }

    private val defaultFlash: LiteFlashRepository by lazy { LiteFlashRepository(api) }

    val uploads: LiteRunUploads get() = uploadsOverride ?: defaultUploads
    val flash: LiteFlashRepository get() = flashOverride ?: defaultFlash

    /** 화면 검사용 — 서버 없이 라이트 결과 · 번개를 그린다. 앱 코드는 부르지 않는다 */
    @androidx.annotation.VisibleForTesting
    fun useForTest(uploads: LiteRunUploads? = null, flash: LiteFlashRepository? = null) {
        uploadsOverride = uploads
        flashOverride = flash
    }
}
