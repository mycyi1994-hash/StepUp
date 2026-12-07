package com.stepup.android.data.remote

import com.stepup.android.domain.lite.LiteMe
import com.stepup.android.domain.lite.LiteRun

/**
 * LITE 계정(1차 약속 LITE-CONTRACT) — `lite_join` · `lite_me` · `lite_runs` · `lite_run` · `lite_account_delete`. 모두 로그인한 사람(auth.uid()) 기준이다.
 * 러닝 올리기(`lite_record_run`) · 라이트 번개(`lite_flash_list` …)는 러닝 쪽 LiteRunApi 가 맡는다.
 *
 * 서버에 함수가 없거나(PGRST202 · 404 — 라이트 서버 0135 전) 라이트를 꺼 두었으면(42501 `lite_disabled`) [LiteCall.Missing] —
 * 화면은 라이트 숫자를 숨긴다(죽지 않는다). 대답 모양은 서버 0135 그대로(경로는 PRO 와 같은 글자 "위도,경도,epoch ms;…", 없으면 '').
 */
class LiteApi(private val server: StepUpServer) {

    /** 라이트 계정이 없으면 만든다(기본 신발 하나 · 여러 번 불러도 하나) — 대답은 lite_me 와 같다 */
    suspend fun join(): LiteCall<LiteMe> = call("lite_join", "{}", LiteMe::parse)

    suspend fun me(): LiteCall<LiteMe> = call("lite_me", "{}", LiteMe::parse)

    /** 최근 러닝부터 [limit] 개 — [before](epoch ms)를 주면 그보다 앞에 시작한 것만(다음 장) */
    suspend fun runs(limit: Int = PAGE, before: Long? = null): LiteCall<List<LiteRun>> =
        call("lite_runs", runsBody(limit, before), LiteRun::parseList)

    /** 러닝 하나 — 경로 · 까닭까지 */
    suspend fun run(id: String): LiteCall<LiteRun> {
        if (!isRunId(id)) return LiteCall.Failed
        return call("lite_run", jsonBody { put("p_id", id) }, LiteRun::parseOne)
    }

    /**
     * 라이트 계정만 지운다(서버 0135 lite_account_delete — 라이트 러닝 · 포인트 · 신발 · 계정 줄, 이 사람 것만). 프로 계정 · 로그인은 그대로.
     * 여러 번 불러도 같다(이미 지웠으면 지울 것이 없다) — 답을 잃었으면 다시 눌러도 된다
     */
    suspend fun deleteAccount(): LiteCall<Unit> = call("lite_account_delete", "{}") { }

    private suspend fun <T> call(fn: String, body: String, parse: (String) -> T?): LiteCall<T> =
        callOf(server.authed { token -> server.http.post("${server.restUrl}/rpc/$fn", body, server.headers(token)) }, parse)

    companion object {
        const val PAGE = 30

        internal fun runsBody(limit: Int, before: Long?): String = jsonBody {
            put("p_limit", limit.coerceIn(1, 100))
            if (before != null) put("p_before", before.toIsoInstant())
        }

        /** 러닝 번호 — uuid 모양(숫자 번호도 받는다). 다른 글자는 보내지 않는다 */
        internal fun isRunId(id: String): Boolean =
            Regex("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$|^[0-9]{1,19}$").matches(id)

        internal fun missing(reason: String): Boolean =
            RunnerLevelApi.missingFunction(reason) || reason.endsWith("(404)") || "lite_disabled" in reason

        internal fun <T> callOf(result: ServerResult<String>, parse: (String) -> T?): LiteCall<T> = when (result) {
            is ServerResult.Ok -> parse(result.value)?.let { LiteCall.Ok(it) } ?: LiteCall.Failed
            // 함수가 없다(PGRST202 · 몸통 없는 404 — postgrestMessage 가 "… (404)" 로 끝난다) · 서버가 라이트를 껐다(42501 lite_disabled)
            // → 숫자를 숨긴다. 남의 · 없는 러닝(22023 run_not_found) · 로그인 없음(28000)은 못 읽음
            is ServerResult.Rejected ->
                if (missing(result.reason)) LiteCall.Missing else LiteCall.Failed
            is ServerResult.SignInRequired -> LiteCall.SignIn
            is ServerResult.Retry -> LiteCall.Failed
        }
    }
}

sealed interface LiteCall<out T> {
    data class Ok<T>(val value: T) : LiteCall<T>

    /** 서버에 라이트 함수가 없다 — 앱이 켜진 동안 다시 묻지 않는다(숫자를 숨긴다) */
    data object Missing : LiteCall<Nothing>

    /** 다시 로그인해야 한다 */
    data object SignIn : LiteCall<Nothing>

    /** 연결이 끊겼거나 읽지 못했다 — 다음에 다시 */
    data object Failed : LiteCall<Nothing>
}
