package com.stepup.android.data.remote

import com.stepup.android.domain.PupFeed
import com.stepup.android.domain.PupState

/**
 * 스댕이 키우기 = 출석(서버 0129). `pup_me` 는 읽기만, `pup_feed` 는 오늘 밥(또는 목표를 채웠으면 간식)을 한 번 준다 —
 * 같은 날 다시 불러도 두 번 주지 않는다(서버가 날짜로 막는다). 서버에 0129 가 없으면 [PupCall.Missing](입구를 숨긴다).
 */
class PupApi(private val server: StepUpServer) {

    suspend fun me(): PupCall<PupState> =
        callOf(server.authed { token -> server.http.post("${server.restUrl}/rpc/pup_me", "{}", server.headers(token)) }, PupState::parse)

    suspend fun feed(): PupCall<PupFeed> =
        callOf(server.authed { token -> server.http.post("${server.restUrl}/rpc/pup_feed", "{}", server.headers(token)) }, PupFeed::parse)

    companion object {
        internal fun <T> callOf(result: ServerResult<String>, parse: (String) -> T?): PupCall<T> = when (result) {
            is ServerResult.Ok -> parse(result.value)?.let { PupCall.Ok(it) } ?: PupCall.Failed
            is ServerResult.Rejected -> if (RunnerLevelApi.missingFunction(result.reason)) PupCall.Missing else PupCall.Failed
            is ServerResult.SignInRequired -> PupCall.SignIn
            is ServerResult.Retry -> PupCall.Failed
        }
    }
}

sealed interface PupCall<out T> {
    data class Ok<T>(val value: T) : PupCall<T>

    /** 서버에 함수가 없다(0129 전) — 앱이 켜진 동안 다시 묻지 않는다 */
    data object Missing : PupCall<Nothing>

    data object SignIn : PupCall<Nothing>

    /** 연결이 끊겼거나 읽지 못했다 — 다시 */
    data object Failed : PupCall<Nothing>
}
