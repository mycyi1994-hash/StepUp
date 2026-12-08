package com.stepup.android.data.remote

import com.stepup.android.BuildConfig
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlinx.serialization.decodeFromString
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.contentOrNull

/**
 * 서버가 세션을 받아 내린 결론.
 *
 * 적립액은 **서버가 계산한 값**이다. 앱이 보낸 금액이 아니다 —
 * `supabase/migrations/0003_ledger.sql` 의 `record_session()` 이 걸음 수를
 * 받아 직접 계산한다. 그래서 앱이 예상한 금액과 다를 수 있고, 다르면
 * 서버 쪽이 맞다.
 */
@Serializable
data class SessionRecorded(
    @SerialName("session_id") val sessionId: Long,
    /** CLEAN · FLAGGED · VOID */
    val verdict: String,
    @SerialName("points_awarded") val pointsAwarded: Double,
    /** 이 세션까지 반영한 잔고 */
    val balance: Double,
    /**
     * 판정 까닭(0089) — 적립이 0 이거나 줄어든 까닭. 서버 글 그대로(여러 개면 " · " 로 이어진다). 예전 서버는 보내지 않는다 — 빈 글자.
     */
    @SerialName("verdict_reason") val verdictReason: String? = null,
    /** 이 러닝 보상의 운(0116 — 0.7 ~ 1.3, 평균 1). 무효 · 예전 서버는 null */
    @SerialName("reward_luck") val rewardLuck: Double? = null,
)

@Serializable
private data class BalanceRow(val balance: Double)

/**
 * 소식 한 줄.
 *
 * 본문은 없다 — 제목·출처·날짜·원문 링크까지만 담는다. 남의 기사를 옮겨
 * 오지 않고 읽으려면 원문으로 보낸다.
 */
@Serializable
data class NewsItemRow(
    val url: String,
    val title: String,
    val source: String,
    val summary: String = "",
    @SerialName("published_at") val publishedAt: String,
)

/**
 * 순위표 한 줄.
 *
 * `total` 은 받은 줄 수가 아니라 **순위에 오른 전체 인원**이다. 서버는 상위
 * 몇 명과 내 줄만 보내므로, 받은 줄을 세면 "21명 중 47등" 같은 말이 된다.
 */
@Serializable
data class LeaderboardRow(
    val rank: Int,
    @SerialName("user_id") val userId: String,
    val name: String,
    val monogram: String,
    @SerialName("top_speed_kmh") val topSpeedKmh: Double,
    @SerialName("active_sec") val activeSec: Long,
    val sup: Double,
    @SerialName("is_me") val isMe: Boolean,
    val total: Int,
)

/** 서버 호출의 결말 */
/** 계정 삭제 결과 — 모르는 것을 성공이나 실패로 단정하지 않는다 */
enum class AccountDeletion { Deleted, NotDeleted, Unknown }

sealed interface ServerResult<out T> {
    data class Ok<T>(val value: T) : ServerResult<T>

    /** 서버가 거절했다. 다시 보내도 같다. */
    data class Rejected(val reason: String) : ServerResult<Nothing>

    /** 지금은 안 되지만 나중에는 된다. */
    data class Retry(val reason: String) : ServerResult<Nothing>

    /** 사용자가 다시 로그인해야 한다. */
    data class SignInRequired(val reason: String) : ServerResult<Nothing>
}

/**
 * StepUp 서버(Supabase).
 *
 * 부르는 것은 둘뿐이다 — 세션을 기록하고, 잔고를 읽는다. 표에 직접 쓰지
 * 않는 이유는 앱에 박힌 키를 누구나 꺼낼 수 있기 때문이다. 기록은 서버
 * 함수만 할 수 있고, 그 함수가 금액을 직접 정한다.
 */
class StepUpServer(
    private val baseUrl: String,
    private val apiKey: String,
    private val sessions: SessionHolder,
    internal val http: HttpPoster = UrlConnectionPoster(),
    /** 이 앱의 판(스토어 번호 — [AppVersionHeader.storeNumber]). 요청마다 [AppVersionHeader.NAME] 머리글로 보낸다(서버 0120) */
    private val appVersion: Int = AppVersionHeader.storeNumber(BuildConfig.VERSION_CODE),
    /** 단조 시계(ms) — 업데이트가 필요하다고 들은 뒤 다시 물을 때를 잰다 */
    private val clockMs: () -> Long = { System.nanoTime() / 1_000_000 },
) {

    val isConfigured: Boolean get() = baseUrl.isNotBlank() && apiKey.isNotBlank()

    internal val restUrl get() = "${baseUrl.trimEnd('/')}/rest/v1"

    /** 엣지 함수(supabase/functions) — 로그인한 사람의 출입증을 [headers] 로 싣는다(라이트 플러스 확인 play-billing) */
    internal val functionsUrl get() = "${baseUrl.trimEnd('/')}/functions/v1"

    /** 접속 코드 문(0079)이 요청을 막았을 때(403 access_required) 부른다 — 권한을 다시 묻게. 앱이 정한다 */
    @Volatile
    var onAccessRequired: (() -> Unit)? = null

    private val _updateRequired = MutableStateFlow(false)

    /**
     * 강제 업데이트(서버 0120) — 운영자가 정한 가장 낮은 판보다 이 앱이 옛 판이라 서버가 요청을 426 `update_required` 로 막았다.
     * 앱 전체가 업데이트 화면을 본다. 서버가 다시 받아 주면(2xx) 풀린다 — 업데이트하면 앱이 새로 켜지므로 폰에 적어 두지 않는다.
     */
    val updateRequired: StateFlow<Boolean> = _updateRequired.asStateFlow()

    /** 마지막으로 426 을 받은 때([clockMs]) — 그 뒤 [UPDATE_RECHECK_MS] 동안은 서버에 보내지 않는다(같은 답만 온다) */
    @Volatile
    private var updateBlockedAtMs = 0L

    /** 업데이트가 필요하다고 들은 지 얼마 안 됐다 — 보내지 않고 "나중에 다시"로 둔다(서버를 두드리지 않게) */
    internal fun holdingForUpdate(): Boolean =
        _updateRequired.value && clockMs() - updateBlockedAtMs < UPDATE_RECHECK_MS

    /** 받은 답으로 업데이트 문을 맞춘다 — 426 이면 막혔다고 적고 true, 2xx 면 풀린 것이다 */
    internal fun noteUpdateGate(response: HttpResponse): Boolean {
        if (response.isUpdateRequired()) {
            updateBlockedAtMs = clockMs()
            _updateRequired.value = true
            return true
        }
        if (response.status in 200..299 && _updateRequired.value) _updateRequired.value = false
        return false
    }

    /**
     * 러닝 세션을 서버에 기록한다.
     *
     * 같은 세션을 다시 보내도 안전하다. 서버가 (사용자, 시작시각)으로
     * 중복을 걸러 내고 원래 결과를 그대로 돌려준다 — 지하철에서 응답을
     * 못 받고 재시도하는 일이 흔하기 때문이다.
     */
    suspend fun recordSession(
        startedAtMillis: Long,
        endedAtMillis: Long,
        steps: Int,
        durationSec: Long,
        track: String,
        boostBps: Int,
        partySize: Int,
        faction: String,
        expectedUserId: String,
        mockLocation: Boolean = false,
        /** 출발 때 신은 신발의 서버 번호 — 0 이면 보내지 않는다(서버가 올릴 때 신은 신발을 쓴다) */
        sneakerId: Long = 0,
    ): ServerResult<SessionRecorded> {
        fun body(withSneaker: Boolean) = jsonBody {
            put("p_started_at", startedAtMillis.toIsoInstant())
            put("p_ended_at", endedAtMillis.toIsoInstant())
            put("p_steps", steps)
            put("p_duration_sec", durationSec)
            put("p_track", track)
            put("p_boost_bps", boostBps)
            put("p_party_size", partySize)
            put("p_faction", faction)
            put("p_mock_location", mockLocation)
            // 출발 때 신은 신발(0089) — 사실만 알린다. 내 신발인지 · 닳는 양 · 적립은 서버가 정한다
            if (withSneaker) put("p_sneaker", sneakerId)
        }

        suspend fun send(withSneaker: Boolean) = authed(expectedUserId) { token ->
            http.post(
                url = "$restUrl/rpc/record_session",
                body = body(withSneaker),
                headers = headers(token),
            )
        }.mapBody { text ->
            // 이 함수는 표를 돌려주므로 배열로 온다. 행이 없으면 뭔가 잘못된 것이다.
            serverJson.decodeFromString<List<SessionRecorded>>(text).firstOrNull()
        }

        val first = send(withSneaker = sneakerId > 0)
        // 서버에 0089 가 아직 없으면(PGRST202 — p_sneaker 를 받는 함수가 없다) 신발 번호 없이 다시 보낸다.
        // 거절(REJECTED)로 두면 이 러닝은 다시 올라가지 않는다
        val missing = first is ServerResult.Rejected &&
            ("Could not find the function" in first.reason || "PGRST202" in first.reason)
        return if (sneakerId > 0 && missing) send(withSneaker = false) else first
    }

    /**
     * 개인 순위표.
     *
     * 상위 [limit] 명과 **내 줄**이 함께 온다. 상위만 받으면 300등인 사람은
     * 자기 자리를 영영 모르고, 그러면 순위표는 남의 이야기가 된다.
     *
     * @param board TOP_SPEED · LONGEST_TIME · TOTAL_SUP
     * @param period DAY · WEEK · MONTH · ALL. 그 기간 안의 기록만 센다.
     */
    suspend fun leaderboard(
        board: String,
        limit: Int = 20,
        period: String = "ALL",
    ): ServerResult<List<LeaderboardRow>> {
        val body = jsonBody {
            put("p_board", board)
            put("p_limit", limit)
            put("p_period", period)
        }
        return authed { token ->
            http.post("$restUrl/rpc/leaderboard", body, headers(token))
        }.mapBody { text -> serverJson.decodeFromString<List<LeaderboardRow>>(text) }
    }

    /**
     * 과속이 30초 이어져 러닝을 멈췄다고 알린다(`report_overspeed_stop`, 서버 0065) — 서버가 신은 신발의 남은 내구도를 절반으로
     * 줄이고 멈춘 때부터 10분 러닝 금지를 적는다. 같은 러닝(시작 시각)을 다시 보내도 한 번만 깎는다.
     */
    suspend fun reportOverspeedStop(
        startedAtMillis: Long,
        stoppedAtMillis: Long,
        expectedUserId: String,
        /** 출발 때 신은 서버 신발(0110) — 서버가 그 신발에 패널티를 준다. 0 이면 보내지 않는다(서버가 지금 신은 신발로) */
        sneakerId: Long = 0,
    ): ServerResult<Unit> {
        fun body(withSneaker: Boolean) = jsonBody {
            put("p_started_at", startedAtMillis.toIsoInstant())
            put("p_stopped_at", stoppedAtMillis.toIsoInstant())
            if (withSneaker) put("p_sneaker", sneakerId)
        }
        suspend fun send(withSneaker: Boolean) = authed(expectedUserId) { token ->
            http.post("$restUrl/rpc/report_overspeed_stop", body(withSneaker), headers(token))
        }.mapBody { }

        val first = send(withSneaker = sneakerId > 0)
        // 서버에 0110 이 아직 없으면(PGRST202 — p_sneaker 를 받는 함수가 없다) 신발 번호 없이 다시 보낸다(record_session 과 같은 방식)
        val missing = first is ServerResult.Rejected &&
            ("Could not find the function" in first.reason || "PGRST202" in first.reason)
        return if (sneakerId > 0 && missing) send(withSneaker = false) else first
    }

    /** 방금 올린 러닝이 어느 크루의 러닝이었는지 적는다(`session_tag_crew`). */
    suspend fun tagSessionCrew(startedAtMillis: Long, crewId: String, expectedUserId: String): ServerResult<Unit> {
        val body = jsonBody {
            put("p_started_at", startedAtMillis.toIsoInstant())
            put("p_crew", crewId)
        }
        return authed(expectedUserId) { token ->
            http.post("$restUrl/rpc/session_tag_crew", body, headers(token))
        }.mapBody { }
    }

    /**
     * 계정 삭제(`account_delete`). 서버의 프로필·러닝·원장·글·코스·땅 표시가 함께
     * 지워지고 되돌릴 수 없다. 크루장이면 가장 오래된 크루원에게 넘어간다.
     */
    /**
     * 계정 삭제(account_delete). 결과를 셋으로 나눈다 — 지웠다 · 지우지 않았다(보내지 못했거나 서버가 거절) ·
     * 모른다(보냈는데 응답을 받지 못했다 — 처리됐을 수 있다). 모를 때 자동으로 다시 보내지 않는다.
     */
    suspend fun deleteAccount(): AccountDeletion {
        if (!isConfigured) return AccountDeletion.NotDeleted
        val token = when (val t = sessions.accessToken()) {
            is TokenResult.Ok -> t.accessToken
            else -> return AccountDeletion.NotDeleted
        }
        val response = http.post("$restUrl/rpc/account_delete", "{}", headers(token))
        noteUpdateGate(response)
        return when {
            response.status in 200..299 -> AccountDeletion.Deleted
            // 끊김(0) · 서버 오류(5xx)는 요청이 처리됐는지 알 수 없다
            response.status == 0 || response.status >= 500 -> AccountDeletion.Unknown
            response.status == 401 -> {
                sessions.markExpired(token)
                AccountDeletion.NotDeleted
            }
            else -> AccountDeletion.NotDeleted
        }
    }

    /** 지금 잔고. 서버 원장의 합이다. */
    suspend fun balance(): ServerResult<Double> =
        authed { token ->
            http.get(
                url = "$restUrl/sup_balances?select=balance",
                headers = headers(token),
            )
        }.mapBody { text ->
            // 아직 한 번도 적립한 적이 없으면 행이 없다. 그건 오류가 아니라 0이다.
            serverJson.decodeFromString<List<BalanceRow>>(text).firstOrNull()?.balance ?: 0.0
        }

    /**
     * 러닝 소식. 로그인하지 않아도 읽힌다.
     *
     * 이 표는 하루 한 번 수집기가 채우고(.github/workflows/news-refresh.yml)
     * 앱은 읽기만 한다. 쓰기는 RLS 가 막아 두었다.
     */
    suspend fun newsItems(kind: String, limit: Int = 30): ServerResult<List<NewsItemRow>> =
        anonGet(
            "$restUrl/news_items?select=url,title,source,summary,published_at" +
                "&kind=eq.$kind&order=published_at.desc&limit=$limit"
        ).mapBody { serverJson.decodeFromString<List<NewsItemRow>>(it) }

    // ── 공통 ────────────────────────────────────────────────────────

    internal fun headers(token: String) = mapOf(
        "apikey" to apiKey,
        "Authorization" to "Bearer $token",
        "Content-Type" to "application/json",
        // 이 앱의 판(서버 0120 — 운영자가 정한 판보다 옛 앱은 426 update_required). 없으면 서버는 0(예전 앱)으로 본다
        AppVersionHeader.NAME to appVersion.toString(),
    )

    /** 출입증을 챙겨서 요청하고, 응답을 결말로 옮긴다. */
    internal suspend fun authed(
        expectedUserId: String? = null,
        call: suspend (String) -> HttpResponse,
    ): ServerResult<String> {
        if (!isConfigured) return ServerResult.Retry("서버 주소가 설정되지 않았습니다")

        val token = when (val t = sessions.accessToken()) {
            is TokenResult.Ok -> {
                // Check the identity attached to this exact token, not an earlier store read.
                if (expectedUserId != null && (expectedUserId.isBlank() || t.userId != expectedUserId)) {
                    return ServerResult.SignInRequired("이 러닝을 시작한 계정으로 로그인해 주세요")
                }
                t.accessToken
            }
            is TokenResult.Unavailable -> return ServerResult.Retry(t.reason)
            is TokenResult.SignInRequired -> return ServerResult.SignInRequired(t.reason)
        }

        // 서버가 이 판을 더는 받지 않는다고 했다 — 잠시 보내지 않는다(업데이트 화면이 떠 있다)
        if (holdingForUpdate()) return ServerResult.Retry(UPDATE_REQUIRED_REASON)

        val response = call(token)
        return when {
            // 강제 업데이트(0120) — 거절이 아니라 "나중에 다시"다: 업데이트하면 같은 요청(올리지 못한 러닝 등)이 된다
            noteUpdateGate(response) -> ServerResult.Retry(UPDATE_REQUIRED_REASON)
            response.status in 200..299 -> ServerResult.Ok(response.body)
            response.status == 0 -> ServerResult.Retry(response.body)
            // 출입증이 방금 만료됐을 수 있다. 다음 차례에 갱신해서 다시 시도한다.
            response.status == 401 -> {
                sessions.markExpired(token)
                ServerResult.Retry("인증이 만료되었습니다")
            }
            // 429 는 요청이 몰린 것, 5xx 는 서버 문제 — 둘 다 나중에 다시.
            response.status == 429 || response.status >= 500 ->
                ServerResult.Retry("서버가 바쁩니다 (${response.status})")
            // 접속 코드 문에 막혔다 — 코드를 넣은 뒤라면 권한을 다시 물어 문을 연다(자주 묻지 않는 것은 받는 쪽이 정한다).
            // 거절(Rejected)이 아니라 "나중에 다시"다: 문이 열리면 같은 요청이 된다. 거절로 두면 올리기 일꾼이 그사이 러닝을
            // 영영 "적립 안 됨"으로 굳히고, 아이템 묶기 · 과속 신고도 버렸다(2026-11-17 점검 #10)
            response.isAccessRequired() -> {
                runCatching { onAccessRequired?.invoke() }
                ServerResult.Retry(ACCESS_REQUIRED_REASON)
            }
            else -> ServerResult.Rejected(response.postgrestMessage())
        }
    }

    /**
     * 로그인 없이 읽는다.
     *
     * 소식은 가려 둘 것이 아니고, 로그인을 시켜야만 보인다면 처음 앱을 연
     * 사람에게 빈 탭을 보여 주게 된다. 표 쪽 RLS 가 읽기만 열어 두었다.
     */
    /**
     * 로그인했으면 그 자격으로, 아니면 anon 으로 부른다.
     *
     * 대회·뉴스는 로그인하지 않아도 볼 수 있어야 한다. 다만 로그인해 있으면
     * 저장 여부(관심 대회)가 함께 와야 하므로, 있을 때는 출입증을 쓴다.
     */
    internal suspend fun openPost(url: String, body: String): ServerResult<String> {
        if (!isConfigured) return ServerResult.Retry("서버 주소가 설정되지 않았습니다")
        if (holdingForUpdate()) return ServerResult.Retry(UPDATE_REQUIRED_REASON)
        val token = (sessions.accessToken() as? TokenResult.Ok)?.accessToken
        val response = http.post(
            url,
            body,
            if (token != null) headers(token) else anonHeaders(),
        )
        noteUpdateGate(response)
        if (response.isAccessRequired()) runCatching { onAccessRequired?.invoke() }
        return response.toResult()
    }

    internal fun anonHeaders() = mapOf(
        "apikey" to apiKey,
        "Authorization" to "Bearer $apiKey",
        "Content-Type" to "application/json",
        AppVersionHeader.NAME to appVersion.toString(),
    )

    internal suspend fun anonGet(url: String): ServerResult<String> {
        if (!isConfigured) return ServerResult.Retry("서버 주소가 설정되지 않았습니다")
        if (holdingForUpdate()) return ServerResult.Retry(UPDATE_REQUIRED_REASON)
        return http.get(url, anonHeaders()).also { noteUpdateGate(it) }.toResult()
    }

    companion object {
        /** 426 을 받은 뒤 다시 서버에 물어보기까지(5분) — 운영자가 판을 내렸으면 그때 풀린다 */
        const val UPDATE_RECHECK_MS = 5 * 60_000L
    }
}

/** 요청마다 보내는 이 앱의 판(서버 0120 강제 업데이트) — 서버 `public.access_gate` 가 읽는다 */
object AppVersionHeader {
    const val NAME = "x-stepup-version"

    /**
     * 스토어 번호 — versionCode 의 끝 세 자리. 테스트 · 개발 빌드의 versionCode 는 데이터베이스 판 × 1000 + 스토어 번호라 그것을 뺀다
     * (운영자에게 알리는 판 `app_client_report` 와 같은 규칙)
     */
    fun storeNumber(versionCode: Int): Int = Math.floorMod(versionCode, 1000)
}

/** 서버 응답(JSON 글자)을 화면이 쓰는 값으로. 못 읽으면 나중에 다시 한다. */
internal fun <T> ServerResult<String>.mapBody(transform: (String) -> T?): ServerResult<T> =
    when (this) {
        is ServerResult.Ok -> {
            val parsed = runCatching { transform(value) }.getOrNull()
            if (parsed == null) ServerResult.Retry("응답을 이해할 수 없습니다")
            else ServerResult.Ok(parsed)
        }
        is ServerResult.Rejected -> this
        is ServerResult.Retry -> this
        is ServerResult.SignInRequired -> this
    }

internal val serverJson = Json { ignoreUnknownKeys = true }

/** 응답 코드를 결말로. 다시 해 볼 것과 그래 봐야 같은 것을 가른다. */
internal fun HttpResponse.toResult(): ServerResult<String> = when {
    status in 200..299 -> ServerResult.Ok(body)
    status == 0 -> ServerResult.Retry(body)
    status == 401 -> ServerResult.Retry("인증이 만료되었습니다")
    status == 429 || status >= 500 -> ServerResult.Retry("서버가 바쁩니다 ($status)")
    // 강제 업데이트(0120) — 업데이트하면 된다. 거절로 굳히지 않는다
    isUpdateRequired() -> ServerResult.Retry(UPDATE_REQUIRED_REASON)
    // 접속 코드 문 — 문이 열리면 된다. 거절로 굳히지 않는다([StepUpServer.authed] 와 같다)
    isAccessRequired() -> ServerResult.Retry(ACCESS_REQUIRED_REASON)
    else -> ServerResult.Rejected(postgrestMessage())
}

/** 접속 코드 문(서버 0079 `public.access_gate`)이 막은 답 — 403 · `access_required` */
internal fun HttpResponse.isAccessRequired(): Boolean = status == 403 && body.contains("access_required")

/** 접속 코드 문에 막혔을 때의 [ServerResult.Retry] 까닭 — 문이 열리면 같은 요청을 다시 보낸다 */
internal const val ACCESS_REQUIRED_REASON = "access_required"

/**
 * 강제 업데이트(서버 0120 `public.access_gate`)가 막은 답 — 426 이거나, PostgREST 오류 글의 message · hint 가 `update_required` 인 4xx.
 * 다른 오류 글에 같은 낱말이 섞여도 잘못 읽지 않게 칸 값으로 본다
 */
internal fun HttpResponse.isUpdateRequired(): Boolean {
    if (status == 426) return true
    if (status !in 400..499) return false
    if (!body.contains(UPDATE_REQUIRED_REASON)) return false
    val obj = runCatching { Json.parseToJsonElement(body) }.getOrNull() as? JsonObject ?: return false
    return listOf("message", "hint").any { key -> (obj[key] as? JsonPrimitive)?.contentOrNull == UPDATE_REQUIRED_REASON }
}

/** 강제 업데이트에 막혔을 때의 [ServerResult.Retry] 까닭 — 업데이트하면 같은 요청을 다시 보낸다 */
internal const val UPDATE_REQUIRED_REASON = "update_required"

/**
 * Postgres 가 보낸 실패 이유를 꺼낸다.
 *
 * 함수에서 raise 한 메시지(예: "SUP가 부족합니다")가 여기 들어 있다.
 * 흘리면 사용자에게 "알 수 없는 오류"만 보여주게 된다.
 */
internal fun HttpResponse.postgrestMessage(): String {
    val obj = runCatching { Json.parseToJsonElement(body) }.getOrNull() as? JsonObject
    val message = listOf("message", "hint", "details")
        .firstNotNullOfOrNull { key -> (obj?.get(key) as? JsonPrimitive)?.contentOrNull }
    return message ?: "요청이 거절되었습니다 ($status)"
}

/** epoch 밀리초를 Postgres 가 읽는 ISO-8601 UTC 문자열로. */
internal fun Long.toIsoInstant(): String = java.time.Instant.ofEpochMilli(this).toString()

/** 손으로 JSON 을 만들 때 따옴표·역슬래시로 깨지지 않게. */
internal fun jsonBody(build: MutableMap<String, Any>.() -> Unit): String {
    val map = LinkedHashMap<String, Any>().apply(build)
    return map.entries.joinToString(",", "{", "}") { (key, value) ->
        val encoded = when (value) {
            is String -> value.asJsonString()
            is Number -> value.toString()
            is Boolean -> value.toString()
            // 서버 함수에 "값 없음"을 넘길 때. 문자열 "null" 과는 다르다.
            is JsonNull -> "null"
            else -> value.toString().asJsonString()
        }
        "${key.asJsonString()}:$encoded"
    }
}
