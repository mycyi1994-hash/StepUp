package com.stepup.android.data.repo

import android.content.Context
import android.content.SharedPreferences
import com.stepup.android.domain.CrewRunLive
import com.stepup.android.service.WalkSessionState
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.emptyFlow

/** 크루 러닝 상태 알림이 적어 두는 값 — 안드로이드 설정 파일(crew_run_beats, 예전 이름 그대로) */
class PrefsBeatStore(private val prefs: SharedPreferences) : CrewBeatStore {
    override fun get(key: String): Long? = if (prefs.contains(key)) runCatching { prefs.getLong(key, 0L) }.getOrNull() else null

    override fun put(vararg values: Pair<String, Long?>) {
        val edit = prefs.edit()
        values.forEach { (key, value) -> if (value == null) edit.remove(key) else edit.putLong(key, value) }
        edit.apply()
    }
}

/** 안드로이드 — 설정 파일에 적으며 상태 알림을 건다(공용 [CrewRunRepository.startBeats]) */
fun CrewRunRepository.startBeats(
    scope: CoroutineScope,
    context: Context,
    party: StateFlow<PartyState>,
    run: StateFlow<WalkSessionState>,
    onCrewPool: (startedAt: Long, live: CrewRunLive, empty: Boolean) -> Unit,
    stopRun: () -> Unit,
    onAlone: (leftSec: Int) -> Unit = {},
    onAloneSaved: () -> Unit = {},
    onAloneCleared: () -> Unit = {},
    networkBack: Flow<Int> = emptyFlow(),
) = startBeats(
    scope, PrefsBeatStore(context.getSharedPreferences(CrewRunRepository.PREFS, Context.MODE_PRIVATE)), party, run, onCrewPool, stopRun,
    onAlone, onAloneSaved, onAloneCleared, networkBack,
)
