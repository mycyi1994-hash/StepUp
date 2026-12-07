package com.stepup.android.data.repo

import com.stepup.android.data.remote.PupCall
import com.stepup.android.domain.BottlePour
import com.stepup.android.domain.CrewLuckPreview
import com.stepup.android.domain.LuckOdds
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
    /** 폰의 신발 번호 → 서버 번호(확률 표 · 병 붓기) */
    private val serverIdOf: suspend (Long) -> Long = { it },
    private val fetchOdds: suspend (Long) -> PupCall<LuckOdds> = { PupCall.Missing },
    private val pour: suspend (Long) -> PupCall<BottlePour> = { PupCall.Missing },
    private val fetchCrew: suspend (Long) -> PupCall<CrewLuckPreview?> = { PupCall.Missing },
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

    /** 신발 하나의 행운 확률 표 — 5판이 아니거나 못 읽으면 null */
    suspend fun odds(localId: Long): LuckOdds? {
        if (_missing.value || StatV5Live.state.value?.on != true) return null
        return (fetchOdds(serverIdOf(localId)) as? PupCall.Ok)?.value
    }

    /**
     * 경험치 병을 그 신발에 붓고 다시 읽는다 — 못 보냈으면 null. 답을 잃었어도 서버에서는 부어졌을 수 있어 그때도 다시 읽는다
     * (예전엔 붓고 난 병이 화면에 그대로 남아 다시 붓기를 눌렀다)
     */
    suspend fun pourBottle(localId: Long): BottlePour? {
        val r = (pour(serverIdOf(localId)) as? PupCall.Ok)?.value
        runCatching { refresh() }
        return r
    }

    suspend fun crewPreview(partyId: Long): CrewLuckPreview? {
        if (_missing.value || StatV5Live.state.value?.on != true) return null
        return (fetchCrew(partyId) as? PupCall.Ok)?.value
    }

    fun forgetAccount() {
        StatV5Live.set(null)
    }
}
