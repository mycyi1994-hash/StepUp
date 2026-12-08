package com.stepup.android.data.remote

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.decodeFromString

/** lite_record_run 의 답(서버 0135) — 포인트 · 오늘 받은 포인트 · 오늘 최대 · 신은 신발 레벨 · 레벨이 올랐나 · 판정(OK | VOID)과 까닭 */
@Serializable
data class LiteRunRecorded(
    val ok: Boolean = true,
    @SerialName("run_id") val runId: String = "",
    val points: Int = 0,
    @SerialName("today_points") val todayPoints: Int = 0,
    @SerialName("today_cap") val todayCap: Int = 0,
    val level: Int = 0,
    @SerialName("level_up") val levelUp: Boolean = false,
    val verdict: String = "",
    /** 무효(VOID)면 사람 말 한 문장 — 서버 글 그대로. OK 면 빈 글자 */
    val reason: String = "",
    // ── 경제 2판(서버 0144) — 1판 대답에는 없다(0 · false — 화면은 예전 그대로) ──
    /** 체력이 덮은 시간 · 덮지 못한 시간(포인트 없이 기록만) · 덮지 못한 걸음 */
    @SerialName("counted_sec") val countedSec: Long = 0,
    @SerialName("uncounted_sec") val uncountedSec: Long = 0,
    @SerialName("uncounted_steps") val uncountedSteps: Long = 0,
    /** 걸음으로 받은 포인트(소수) */
    @SerialName("walk_points") val walkPoints: Double = 0.0,
    /** 지금 체력 회복 · 2배로 더 받을 수 있다(오늘 러닝만) · 2배로 더해질 포인트(어림) */
    @SerialName("can_recover") val canRecover: Boolean = false,
    @SerialName("can_double") val canDouble: Boolean = false,
    @SerialName("double_bonus") val doubleBonus: Int = 0,
    @SerialName("stamina_left_sec") val staminaLeftSec: Long? = null,
) {
    val accepted: Boolean get() = verdict == VERDICT_OK

    /** 2판 대답인가 — 체력이 덮은 · 덮지 못한 시간이 온다 */
    val economyV2: Boolean get() = countedSec > 0 || uncountedSec > 0 || staminaLeftSec != null

    /**
     * 광고 · 플러스로 더 받은 뒤 다시 읽은 러닝(lite_run)으로 고친 대답 — 결과 화면의 포인트 · 버튼이 따라 바뀐다.
     * 오늘 포인트는 더해진 만큼만 올린다(서버가 상한 안에서 준 값).
     */
    fun settledBy(run: com.stepup.android.domain.lite.LiteRun): LiteRunRecorded = copy(
        points = run.points,
        todayPoints = todayPoints + (run.points - points).coerceAtLeast(0),
        countedSec = run.countedSec,
        uncountedSec = run.uncountedSec,
        uncountedSteps = if (run.uncountedSec <= 0) 0 else uncountedSteps,
        walkPoints = run.walkPoints,
        canRecover = run.canRecover,
        canDouble = run.canDouble,
        doubleBonus = run.doubleBonus,
    )

    companion object {
        const val VERDICT_OK = "OK"
        const val VERDICT_VOID = "VOID"
    }
}

/**
 * 라이트 번개 글 한 줄 — lite_flash_list(0135, 프로 post_feed 줄과 같은 칸 + edition · party_id · party_status). 화면이 쓰는 칸만 읽는다.
 */
@Serializable
data class LiteFlashRow(
    val id: Long,
    val title: String = "",
    val author: String = "",
    @SerialName("meet_at") val meetAt: String? = null,
    val capacity: Int = 0,
    @SerialName("joined_count") val joinedCount: Int = 0,
    val joined: Boolean = false,
    val mine: Boolean = false,
    @SerialName("distance_km") val distanceKm: Double = 0.0,
    @SerialName("party_id") val partyId: Long? = null,
    @SerialName("party_status") val partyStatus: String? = null,
    val edition: String = "LITE",
)

/** 라이트 번개를 연 결과 — 글과 대기실(나는 이미 들어가 있다) */
@Serializable
data class LiteFlashOpened(
    @SerialName("post_id") val postId: Long,
    @SerialName("party_id") val partyId: Long = 0,
)

/** 라이트 러닝 하나를 서버에 적는 쪽 — 올리기 규칙(다시 할지 · 그만둘지)을 네트워크 없이 검사하려고 따로 둔다 */
interface LiteRunRecorder {
    val isConfigured: Boolean

    /** [expectedUserId] — 이 러닝을 적은 계정. 지금 로그인한 계정이 다르면 보내지 않는다(SignInRequired) */
    suspend fun recordRun(body: String, expectedUserId: String): ServerResult<LiteRunRecorded>
}

/**
 * 라이트 러닝 · 라이트 번개러닝의 서버 함수(2026-12-01 서버 0135) — 프로 함수(record_session · post_create · flash_open_quick)를 부르지 않는다.
 * 라이트 계정 · 지난 기록 · 내 정보(lite_join · lite_me · lite_runs · lite_run)는 앱 A 의 [LiteApi] 가 맡는다.
 *
 * 서버에 함수가 없거나(PGRST202 — 아직 올리기 전) 라이트를 꺼 두면(lite_disabled) 거절이 아니라 "나중에 다시"로 읽는다 — 올리지 못한 라이트
 * 러닝은 버려지지 않고 함수가 생기면 그대로 올라간다. 화면은 [unavailable] 로 "지금은 쓸 수 없어요"를 보인다.
 */
class LiteRunApi(private val server: StepUpServer) : LiteRunRecorder {

    override val isConfigured: Boolean get() = server.isConfigured

    override suspend fun recordRun(body: String, expectedUserId: String): ServerResult<LiteRunRecorded> =
        server.authed(expectedUserId) { token ->
            // [body] 는 이미 JSON 객체(LiteRunUploads.body) — 서버 함수의 인자 p 로 그대로 싼다
            server.http.post("${server.restUrl}/rpc/lite_record_run", "{\"p\":$body}", server.headers(token))
        }.let { softenMissing(it) }.mapBody { serverJson.decodeFromString<LiteRunRecorded>(it) }

    /** 앞으로 열릴 · 지금 열린 라이트 번개 — 모이는 시각 순 */
    suspend fun flashList(): ServerResult<List<LiteFlashRow>> =
        server.authed { token -> server.http.post("${server.restUrl}/rpc/lite_flash_list", "{}", server.headers(token)) }
            .mapBody { serverJson.decodeFromString<List<LiteFlashRow>>(it) }

    /**
     * 라이트 번개를 연다(서버 0135 lite_flash_open) — 글(라이트 판, 랜선)과 대기실을 함께 만들고 나를 넣는다. [request] 가 같으면(답을 잃고 다시 누름)
     * 같은 글 · 방이 온다. [leadMinutes] 는 지금부터 출발까지(분, 서버가 3 ~ 60 으로 맞춘다), [title] 은 기본 제목(flash_titles.xml 하나 —
     * 비우면 서버가 "<이름>님의 번개러닝"). 서버 함수 이름 · 인자는 이 한 곳에만 있다 — 바뀌면 여기만 고친다.
     * 프로 번개(flash_open_quick · post_create)로 대신 열지 않는다 — 라이트 번개가 프로 목록에 섞인다.
     */
    suspend fun openFlash(request: String, leadMinutes: Int, title: String? = null): ServerResult<LiteFlashOpened> =
        server.authed { token ->
            server.http.post(
                "${server.restUrl}/rpc/lite_flash_open",
                jsonBody {
                    put("p_request", request)
                    put("p_lead_min", leadMinutes)
                    title?.trim()?.takeIf { it.isNotEmpty() }?.let { put("p_title", it.take(TITLE_MAX)) }
                },
                server.headers(token),
            )
        }.mapBody { serverJson.decodeFromString<LiteFlashOpened>(it) }

    /**
     * 라이트 번개에 참가한다(join_flash — 0135 가 라이트 번개는 라이트 계정만 받게 고쳤다). 참가해야 대기실(party_open)에 들어간다.
     * 라이트 계정이 아직 없어 거절되면(42501 lite_only) 라이트 계정을 만든 뒤(lite_join — 여러 번 불러도 하나) 한 번 더.
     */
    suspend fun joinFlash(postId: Long): ServerResult<Int> {
        suspend fun join() = server.authed { token ->
            server.http.post("${server.restUrl}/rpc/join_flash", jsonBody { put("p_post_id", postId) }, server.headers(token))
        }.mapBody { it.trim().toIntOrNull() }
        val first = join()
        if (first !is ServerResult.Rejected || !first.reason.contains(LITE_ONLY)) return first
        return when (val joined = ensureAccount()) {
            is ServerResult.Ok -> join()
            is ServerResult.Rejected -> joined
            is ServerResult.Retry -> joined
            is ServerResult.SignInRequired -> joined
        }
    }

    /** 라이트 계정이 없으면 만든다(lite_join — 여러 번 불러도 하나, 앱 A 의 라이트 뿌리도 부른다). 답의 칸은 읽지 않는다 */
    suspend fun ensureAccount(): ServerResult<Unit> =
        server.authed { token -> server.http.post("${server.restUrl}/rpc/lite_join", "{}", server.headers(token)) }.mapBody { }

    /** 대기실을 나오며 참가를 거둔다(leave_flash) — 목록의 "N명"이 떠난 사람을 세지 않게. 실패해도 그만이다 */
    suspend fun leaveFlash(postId: Long): ServerResult<Int> =
        server.authed { token ->
            server.http.post("${server.restUrl}/rpc/leave_flash", jsonBody { put("p_post_id", postId) }, server.headers(token))
        }.mapBody { it.trim().toIntOrNull() ?: 0 }

    companion object {
        /** 서버에 아직 함수가 없다(PGRST202) · 라이트를 꺼 두었다(lite_disabled) — 거절이 아니라 기다릴 일 */
        fun unavailable(reason: String): Boolean =
            RunnerLevelApi.missingFunction(reason) || reason.contains(LITE_DISABLED)

        internal const val LITE_DISABLED = "lite_disabled"
        internal const val LITE_ONLY = "lite_only"

        /** 서버가 로그인을 못 봤다(28000 "로그인이 필요합니다") — 다시 로그인하면 된다. 거절로 굳히지 않는다 */
        private fun signInLost(reason: String): Boolean = reason.contains("로그인이 필요합니다") || reason.contains("28000")

        /** 번개 기본 제목의 최대 길이 — 서버가 40자로 자른다 */
        const val TITLE_MAX = 40

        /**
         * 올리기의 "함수 없음 · 라이트 꺼짐 · 로그인 못 봄"은 다시 해 볼 일로 — 거절로 굳히면 그 러닝이 영영 올라가지 않는다.
         * 잘못된 기록(22023 run_invalid · route_too_long)은 다시 보내도 같다 — 거절로 둔다.
         */
        internal fun <T> softenMissing(result: ServerResult<T>): ServerResult<T> = when {
            result !is ServerResult.Rejected -> result
            unavailable(result.reason) -> ServerResult.Retry(result.reason)
            signInLost(result.reason) -> ServerResult.SignInRequired(result.reason)
            else -> result
        }
    }
}
