package com.stepup.android.data.repo

import com.stepup.android.data.remote.PupCall
import com.stepup.android.domain.PupFeed
import com.stepup.android.domain.PupState
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock

/**
 * 스댕이 키우기(출석, 서버 0129) — 러닝 홈의 입구 줄과 스댕이 화면이 같은 값을 본다.
 * 러닝 홈 · 스댕이 화면을 열 때 [refresh], 밥을 주면 [feed] 의 답으로 바꾼다. 서버에 함수가 없으면 [missing] — 입구를 숨긴다.
 */
class PupRepository(
    private val fetch: suspend () -> PupCall<PupState>,
    private val send: suspend () -> PupCall<PupFeed>,
) {
    private val _state = MutableStateFlow<PupState?>(null)

    /** 마지막으로 받은 상태 — 아직 못 읽었으면 null */
    val state: StateFlow<PupState?> = _state.asStateFlow()

    private val _missing = MutableStateFlow(false)

    /** 서버에 0129 가 없다 */
    val missing: StateFlow<Boolean> = _missing.asStateFlow()

    private val lock = Mutex()

    suspend fun refresh(): PupCall<PupState> {
        if (_missing.value) return PupCall.Missing
        return lock.withLock {
            val result = fetch()
            when (result) {
                is PupCall.Ok -> _state.value = result.value
                PupCall.Missing -> _missing.value = true
                PupCall.SignIn -> _state.value = null
                PupCall.Failed -> Unit
            }
            result
        }
    }

    /** 밥(또는 간식) 주기 — 같은 날 두 번 눌러도 서버가 한 번만 준다 */
    suspend fun feed(): PupCall<PupFeed> = lock.withLock {
        val result = send()
        when (result) {
            is PupCall.Ok -> _state.value = result.value.state
            PupCall.Missing -> _missing.value = true
            PupCall.SignIn, PupCall.Failed -> Unit
        }
        result
    }

    /** 계정이 바뀌면 앞 계정의 스댕이를 보이지 않는다 */
    fun forgetAccount() {
        _state.value = null
    }
}
