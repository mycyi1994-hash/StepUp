package com.stepup.android.data.remote

import com.stepup.android.domain.ChallengePast
import com.stepup.android.domain.ChallengeWeek

/**
 * 이번 주 챌린지(서버 0144). 서버에 함수가 없으면 PostgREST 가 함수를 못 찾는다 — [ChallengeResult.Missing](입구를 숨긴다).
 */
class ChallengeApi(private val server: StepUpServer) {

    suspend fun week(): ChallengeResult<ChallengeWeek> =
        weekOf(server.authed { token -> server.http.post("${server.restUrl}/rpc/challenge_week", "{}", server.headers(token)) })

    suspend fun join(code: String): ChallengeResult<ChallengeWeek> =
        weekOf(server.authed { token -> server.http.post("${server.restUrl}/rpc/challenge_join", codeBody(code), server.headers(token)) })

    suspend fun claim(code: String): ChallengeResult<ChallengeWeek> =
        weekOf(server.authed { token -> server.http.post("${server.restUrl}/rpc/challenge_claim", codeBody(code), server.headers(token)) })

    suspend fun history(): ChallengeResult<List<ChallengePast>> =
        resultOf(server.authed { token -> server.http.post("${server.restUrl}/rpc/challenge_history", "{}", server.headers(token)) }) {
            ChallengePast.parse(it)
        }

    companion object {
        /** 코드는 서버 표의 영문 대문자 · 숫자 · 밑줄만 */
        internal fun codeBody(code: String): String =
            "{\"p_code\":\"${code.filter { it.isLetterOrDigit() || it == '_' }}\"}"

        internal fun weekOf(result: ServerResult<String>): ChallengeResult<ChallengeWeek> = resultOf(result) { ChallengeWeek.parse(it) }

        internal fun <T> resultOf(result: ServerResult<String>, parse: (String) -> T?): ChallengeResult<T> = when (result) {
            is ServerResult.Ok -> parse(result.value)?.let { ChallengeResult.Ok(it) } ?: ChallengeResult.Failed
            is ServerResult.Rejected ->
                if (RunnerLevelApi.missingFunction(result.reason)) ChallengeResult.Missing else ChallengeResult.Refused(result.reason)
            is ServerResult.Retry, is ServerResult.SignInRequired -> ChallengeResult.Failed
        }
    }
}

sealed interface ChallengeResult<out T> {
    data class Ok<T>(val value: T) : ChallengeResult<T>
    /** 서버가 거절했다(참여 전 · 달성 전 · 쉬는 중) */
    data class Refused(val reason: String) : ChallengeResult<Nothing>
    /** 서버에 0144 가 없다 */
    data object Missing : ChallengeResult<Nothing>
    /** 연결이 끊겼거나 읽지 못했다 */
    data object Failed : ChallengeResult<Nothing>
}
