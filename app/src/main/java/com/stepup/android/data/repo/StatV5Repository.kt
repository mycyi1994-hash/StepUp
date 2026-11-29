package com.stepup.android.data.repo

import com.stepup.android.data.remote.PupCall
import com.stepup.android.domain.RunLuckResult
import com.stepup.android.domain.StatV5Live
import com.stepup.android.domain.StatV5State
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

/**
 * 능력치 대격변(서버 0130) — 동기화 · 포인트를 나눈 뒤 [refresh] 하고 [StatV5Live] 에 둔다(신발 줄 · 상세 · 출발 전 확인이 본다).
 * 서버 신발 번호는 폰의 신발 번호로 바꿔 둔다([localIdOf]). 서버에 함수가 없으면 [missing] — 모두 지금 셈의 화면 그대로.
 */
class StatV5Repository(
    private val fetch: suspend () -> PupCall<StatV5State>,
    private val fetchRun: suspend (Long) -> PupCall<RunLuckResult>,
    private val localIdOf: suspend (Long) -> Long,
) {
    private val _missing = MutableStateFlow(false)
    val missing: StateFlow<Boolean> = _missing.asStateFlow()

    private val lock = Mutex()

    suspend fun refresh(): PupCall<StatV5State> {
        if (_missing.value) return PupCall.Missing
        return lock.withLock {
            val result = fetch()
            when (result) {
                is PupCall.Ok -> {
                    val v = result.value
                    StatV5Live.set(v.copy(shoes = v.shoes.entries.associate { (serverId, shoe) -> localIdOf(serverId) to shoe }))
                }
                PupCall.Missing -> {
                    _missing.value = true
                    StatV5Live.set(null)
                }
                PupCall.SignIn -> StatV5Live.set(null)
                PupCall.Failed -> Unit
            }
            result
        }
    }

    /** 러닝 하나의 착화감 · 행운 결과 — 5판이 꺼져 있거나 서버에 없으면 null */
    suspend fun runLuck(startedAtMillis: Long): RunLuckResult? {
        if (_missing.value || StatV5Live.state.value?.on != true) return null
        return (fetchRun(startedAtMillis) as? PupCall.Ok)?.value?.takeIf { !it.isEmpty }
    }

    fun forgetAccount() {
        StatV5Live.set(null)
    }
}
