package com.stepup.android.data.repo

import com.stepup.android.data.remote.ChallengeApi
import com.stepup.android.data.remote.ChallengeResult
import com.stepup.android.domain.ChallengePast
import com.stepup.android.domain.ChallengeWeek
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

/**
 * 이번 주 챌린지(서버 0144) — 러닝 시작 줄 · 챌린지 화면 · 달리는 중 한 줄 · 러닝 끝 줄이 같은 값을 본다.
 * 화면을 열 때 · 러닝을 올린 뒤(동기화) [refresh]. [api] 가 없으면(앱 시작 전 · 화면 검사) 아무것도 하지 않는다.
 * 서버가 껐거나 함수가 없으면 [week] 는 null — 입구를 숨긴다.
 */
object ChallengeStore {
    @Volatile
    var api: ChallengeApi? = null

    private val _week = MutableStateFlow<ChallengeWeek?>(null)
    val week: StateFlow<ChallengeWeek?> = _week.asStateFlow()

    @Volatile
    private var missing = false
    private val lock = Mutex()

    /** 화면 검사 · 기기 검사가 값을 넣는다 */
    fun set(value: ChallengeWeek?) { _week.value = value?.takeIf { it.on } }

    suspend fun refresh(): ChallengeWeek? {
        val a = api ?: return _week.value
        if (missing) return null
        return lock.withLock { apply(a.week()) }
    }

    suspend fun join(code: String): ChallengeResult<ChallengeWeek> = act { it.join(code) }

    suspend fun claim(code: String): ChallengeResult<ChallengeWeek> = act { it.claim(code) }

    suspend fun history(): List<ChallengePast>? =
        (api?.history() as? ChallengeResult.Ok)?.value

    fun forgetAccount() { _week.value = null }

    private suspend fun act(call: suspend (ChallengeApi) -> ChallengeResult<ChallengeWeek>): ChallengeResult<ChallengeWeek> {
        val a = api ?: return ChallengeResult.Failed
        return lock.withLock {
            val r = call(a)
            apply(r)
            r
        }
    }

    private fun apply(r: ChallengeResult<ChallengeWeek>): ChallengeWeek? {
        when (r) {
            is ChallengeResult.Ok -> _week.value = r.value.takeIf { it.on }
            ChallengeResult.Missing -> { missing = true; _week.value = null }
            else -> Unit
        }
        return _week.value
    }
}
